# x-lib-serial

Serial ports for [x-lang](https://github.com/jonruttan/x-lang), written in
x: a port opened at a speed and framing, its settings given back, its modem
lines and a break.

x-lib-serial holds the bundle `serial`. It is a library: it has modules and
no entry. It sets a port through x-lang's `Term` (`x/repl/term`).

- `serial/port`, class `Serial`:
  - `open` sets the port to the speed both ways, 8 data bits, no parity,
    one stop bit, no flow control, the modem lines ignored, and every byte
    passed as it is. It answers `(FD . SAVED)`, or raises a label `io`
    naming the device. The port is claimed until it is closed (TIOCEXCL):
    opening it again, from any program but root's, is refused, and
    `open` says it is in use.
  - `close` puts the settings back, all but HUPCL, which stays off, so
    closing leaves DTR and RTS as they are and does not reset a board wired
    to them.
  - `lines` answers the modem lines that are on, of `dtr`, `rts`, `cts`,
    `dsr`, `cd` and `ri`; nil on a pseudo-terminal, which has none.
  - `line!` raises or drops `dtr` or `rts`, the others left as they are.
  - `break!` sends a break for tcsendbreak's default time.

```x
(import serial/port Serial)
(let ((port (Serial open "/dev/ttyUSB0" 9600)))
  (Serial line! port 'dtr #f)
  (Serial lines port)
  (Serial close port))
```

Opening a port can reset a board wired to DTR or RTS, however the port was
last closed. The kernel raises both lines on every open, and an FTDI
adapter's driver, on Linux and macOS alike, first resets the adapter, which
drops them. Nothing `open` can set prevents it: such a board is safe only
while one program keeps the port open, or with the line disconnected.

## Using it

Installed under x's `bundles/` directory, an import of a `serial/` module
finds it with nothing declared:

```sh
make install
```

## Tests

```sh
make check      # the spec suite, what CI gates on
make doctest    # the examples the modules' documentation carries
```

The suite plays the port with a pseudo-terminal. A real port's lines are
checked against a board.

## Licence

MIT No Attribution (MIT-0). See [LICENSE](LICENSE).
