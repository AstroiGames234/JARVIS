param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('move', 'center', 'click', 'right-click', 'double-click', 'scroll', 'type', 'key')]
  [string]$Action,
  [int]$X = 0,
  [int]$Y = 0,
  [int]$Delta = 120,
  [string]$Text = '',
  [string]$Key = '',
  [switch]$PositionSpecified
)

$ErrorActionPreference = 'Stop'
if ($Text.Length -gt 3000) { throw 'Text is limited to 3,000 characters.' }
if (-not ('JarvisDesktopInput' -as [type])) {
  Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class JarvisDesktopInput {
    [StructLayout(LayoutKind.Sequential)]
    private struct MouseInput {
        public int dx;
        public int dy;
        public uint mouseData;
        public uint flags;
        public uint time;
        public IntPtr extraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct KeyboardInput {
        public ushort virtualKey;
        public ushort scanCode;
        public uint flags;
        public uint time;
        public IntPtr extraInfo;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct InputUnion {
        [FieldOffset(0)] public MouseInput mouse;
        [FieldOffset(0)] public KeyboardInput keyboard;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Input {
        public uint type;
        public InputUnion data;
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint count, Input[] inputs, int size);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetCursorPos(int x, int y);

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int index);

    private static void Send(Input[] inputs) {
        uint inserted = SendInput((uint)inputs.Length, inputs, Marshal.SizeOf(typeof(Input)));
        if (inserted != inputs.Length) {
            throw new InvalidOperationException("Windows blocked the requested keyboard or mouse input.");
        }
    }

    private static Input Mouse(uint flags, uint data) {
        return new Input {
            type = 0,
            data = new InputUnion {
                mouse = new MouseInput { mouseData = data, flags = flags, extraInfo = IntPtr.Zero }
            }
        };
    }

    private static Input Keyboard(ushort key, ushort scan, uint flags) {
        return new Input {
            type = 1,
            data = new InputUnion {
                keyboard = new KeyboardInput { virtualKey = key, scanCode = scan, flags = flags, extraInfo = IntPtr.Zero }
            }
        };
    }

    public static void Move(int x, int y) {
        if (!SetCursorPos(x, y)) throw new InvalidOperationException("Windows could not move the mouse pointer to that position.");
    }

    public static void Center() {
        int left = GetSystemMetrics(76);
        int top = GetSystemMetrics(77);
        int width = GetSystemMetrics(78);
        int height = GetSystemMetrics(79);
        Move(left + width / 2, top + height / 2);
    }

    public static void Click(bool right, int count) {
        uint down = right ? 0x0008u : 0x0002u;
        uint up = right ? 0x0010u : 0x0004u;
        var inputs = new List<Input>();
        for (int i = 0; i < count; i++) {
            inputs.Add(Mouse(down, 0));
            inputs.Add(Mouse(up, 0));
        }
        Send(inputs.ToArray());
    }

    public static void Scroll(int delta) {
        Send(new[] { Mouse(0x0800u, unchecked((uint)delta)) });
    }

    public static void TypeText(string text) {
        var inputs = new List<Input>();
        foreach (char character in text) {
            inputs.Add(Keyboard(0, character, 0x0004u));
            inputs.Add(Keyboard(0, character, 0x0006u));
            if (inputs.Count >= 2000) {
                Send(inputs.ToArray());
                inputs.Clear();
            }
        }
        if (inputs.Count > 0) Send(inputs.ToArray());
    }

    private static ushort KeyCode(string name) {
        string key = name.Trim().ToUpperInvariant();
        if (key.Length == 1 && ((key[0] >= 'A' && key[0] <= 'Z') || (key[0] >= '0' && key[0] <= '9'))) return (ushort)key[0];
        if (key.Length >= 2 && key[0] == 'F') {
            int function;
            if (Int32.TryParse(key.Substring(1), out function) && function >= 1 && function <= 24) return (ushort)(0x70 + function - 1);
        }
        switch (key) {
            case "CTRL": case "CONTROL": return 0x11;
            case "SHIFT": return 0x10;
            case "ALT": return 0x12;
            case "WIN": case "WINDOWS": return 0x5B;
            case "ENTER": case "RETURN": return 0x0D;
            case "TAB": return 0x09;
            case "ESC": case "ESCAPE": return 0x1B;
            case "SPACE": return 0x20;
            case "BACKSPACE": return 0x08;
            case "DELETE": case "DEL": return 0x2E;
            case "INSERT": return 0x2D;
            case "HOME": return 0x24;
            case "END": return 0x23;
            case "PAGEUP": return 0x21;
            case "PAGEDOWN": return 0x22;
            case "UP": case "ARROWUP": return 0x26;
            case "DOWN": case "ARROWDOWN": return 0x28;
            case "LEFT": case "ARROWLEFT": return 0x25;
            case "RIGHT": case "ARROWRIGHT": return 0x27;
            case "CAPSLOCK": return 0x14;
            case "PRINTSCREEN": return 0x2C;
            case "PAUSE": return 0x13;
            default: throw new ArgumentException("Use a named key, letter, number, F1 to F24, or a shortcut such as CTRL+C.");
        }
    }

    public static void Press(string combination) {
        string[] parts = combination.Split(new char[] { '+', ' ' }, StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length == 0 || parts.Length > 5) throw new ArgumentException("That key combination is not supported.");
        var modifiers = new List<ushort>();
        for (int i = 0; i < parts.Length - 1; i++) {
            ushort modifier = KeyCode(parts[i]);
            if (modifier != 0x10 && modifier != 0x11 && modifier != 0x12 && modifier != 0x5B && modifier != 0x5C)
                throw new ArgumentException("Only Control, Shift, Alt, and Windows can be combined with another key.");
            modifiers.Add(modifier);
        }
        ushort key = KeyCode(parts[parts.Length - 1]);
        var inputs = new List<Input>();
        foreach (ushort modifier in modifiers) inputs.Add(Keyboard(modifier, 0, 0));
        inputs.Add(Keyboard(key, 0, 0));
        inputs.Add(Keyboard(key, 0, 0x0002u));
        for (int i = modifiers.Count - 1; i >= 0; i--) inputs.Add(Keyboard(modifiers[i], 0, 0x0002u));
        Send(inputs.ToArray());
    }
}
"@
}

switch ($Action) {
  'move' { [JarvisDesktopInput]::Move($X, $Y) }
  'center' { [JarvisDesktopInput]::Center() }
  'click' {
    if ($PositionSpecified) { [JarvisDesktopInput]::Move($X, $Y) }
    [JarvisDesktopInput]::Click($false, 1)
  }
  'right-click' {
    if ($PositionSpecified) { [JarvisDesktopInput]::Move($X, $Y) }
    [JarvisDesktopInput]::Click($true, 1)
  }
  'double-click' {
    if ($PositionSpecified) { [JarvisDesktopInput]::Move($X, $Y) }
    [JarvisDesktopInput]::Click($false, 2)
  }
  'scroll' { [JarvisDesktopInput]::Scroll($Delta) }
  'type' { [JarvisDesktopInput]::TypeText($Text) }
  'key' { [JarvisDesktopInput]::Press($Key) }
}
Write-Output 'OK'