# Serial: a port opened, set and given back, its lines and a break
# @weight 1

A pseudo-terminal's slave stands in for the port: it takes a port's
settings, and has no modem lines, on Darwin or Linux.  A serial port's
lines are checked against a board, outside the suite.

## open

### a port is the slave's descriptor and the settings it had, set 8N1 at the speed

```x
(def p (spec-pty))
(def port (Serial open (rest p) 9600))
(def m (Term modes (Serial fd port)))
(def r (list (< 0 (Serial fd port)) (Serial baud port)
  (List map (fn (_ k) (Assoc get k m)) (list 'cs8 'parenb 'cstopb 'icanon 'echo 'opost 'hupcl))))
(Serial close port) (File close (first p))
r
```
---
    (#t 9600 (#t #f #f #f #f #f #f))

### closing gives the settings back

```x
(def p (spec-pty))
(def s (File open (rest p) (list 'rdwr 'noctty)))
(def before (Assoc get 'icanon (Term modes s)))
(def port (Serial open (rest p) 9600))
(Serial close port)
(def after (Assoc get 'icanon (Term modes s)))
(File close s) (File close (first p))
(list before after)
```
---
    (#t #t)

### a speed that is no baud, a device that cannot be opened, and one that is no terminal, each an io Err

```x
(def p (spec-pty))
(def why (fn (_ path baud) (guard (e (Err label e)) (Serial open path baud) 'opened)))
(def r (list (why (rest p) 9601) (why (rest p) 0) (why "/dev/no-such-port" 9600) (why "/dev/null" 9600)))
(File close (first p))
r
```
---
    ('io 'io 'io 'io)

### an open port refuses another open as in use, and takes one once closed

A macOS pseudo-terminal takes the claim and refuses nobody, so there the
refusal is checked on a serial port, outside the suite.

```x
(def p (spec-pty))
(def port (Serial open (rest p) 9600))
(def try (fn (_) (guard (e (Err text e)) (Serial close (Serial open (rest p) 9600)) "opened")))
(def second (try))
(Serial close port)
(def third (try))
(File close (first p))
(list (match (os-darwin? #t) (#t (Str8 includes? "in use by another program" second))) third)
```
---
    (#t "opened")

## lines

### a pseudo-terminal has none: lines is nil and line! declines

```x
(def p (spec-pty))
(def port (Serial open (rest p) 9600))
(def r (list (Serial lines port) (Serial line! port 'dtr #t) (Serial line! port 'rts #f)))
(Serial close port) (File close (first p))
r
```
---
    (() #f #f)

### only dtr and rts are set: an input line or another name is declined

```x
(def p (spec-pty))
(def port (Serial open (rest p) 9600))
(def r (list (Serial line! port 'cts #t) (Serial line! port 'ri #f) (Serial line! port 'nope #t)))
(Serial close port) (File close (first p))
r
```
---
    (#f #f #f)

## break

### a pseudo-terminal takes a break; a closed descriptor does not

```x
(def p (spec-pty))
(def port (Serial open (rest p) 9600))
(def r (Serial break! port))
(Serial close port) (File close (first p))
(list r (Serial break! port))
```
---
    (#t #f)
