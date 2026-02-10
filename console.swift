import Virtualization
import System

var oldTermios: termios?
var pipe: Pipe?

func configureConsole() -> FileHandle {
  var termios = termios()
  tcgetattr(0, &termios)
  oldTermios = termios
  cfmakeraw(&termios)
  tcsetattr(0, TCSANOW | TCSASOFT, &termios)
  atexit {
    tcsetattr(0, TCSANOW | TCSASOFT | TCSADRAIN, &oldTermios!)
  }

  pipe = Pipe()
  return pipe!.fileHandleForReading
}

func startConsole(_ vm: VZVirtualMachine) {
  let escapeChar: UInt8 = 1 // Ctrl-A
  var escaped = false

  // FileHandle crashes on nonblocking FDs, and Virtualization.framework
  // seems to set stdin as blocking, so reopen the tty fresh.
  let tty = FileHandle(forReadingAtPath: "/dev/tty")!

  try! pipe!.fileHandleForReading.close()
  let w = pipe!.fileHandleForWriting
  // .bytes must run on @MainActor.
  Task<_, Never>.detached { @MainActor in
    do {
      for try await byte in tty.bytes {
        if escaped {
          switch byte {
            case UInt8(ascii: "h"), UInt8(ascii: "H"):
              _ = try vm.requestStop()
            case UInt8(ascii: "x"), UInt8(ascii: "X"):
              exit(0)
            case escapeChar, escapeChar + 64, escapeChar + 96:
              try w.write(contentsOf: [byte])
            default:
              try w.write(contentsOf: [escapeChar, byte])
          }
          escaped = false
        } else if byte == escapeChar {
          escaped = true
        } else {
          try w.write(contentsOf: [byte])
        }
      }
    } catch {
      print("console task caught: \(error)")
    }
  }
}

