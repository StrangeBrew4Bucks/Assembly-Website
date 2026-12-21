; ---------------------------------------------------------------------------
; server.asm - a tiny web server written in x86-64 Linux assembly (NASM)
;
; Serves one HTML page to every visitor on port 8080.
;
; Build:  nasm -f elf64 server.asm -o server.o
;         ld server.o -o server
; Run:    ./server
; Visit:  http://localhost:8080
; ---------------------------------------------------------------------------

; ---- Edit the web page here (keep it on one line, no ' characters) --------
%define HTML '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Hello from Assembly</title><style>body{font-family:Arial,sans-serif;background:#111;color:#eee;text-align:center;margin-top:15vh}h1{color:#fc8042}p{color:#c548d9}</style></head><body><h1>Hello from Assembly!</h1><p>This page is served by a web server written in x86-64 assembly.</p></body></html>'
; ---------------------------------------------------------------------------

%strlen HTML_LEN HTML
%defstr HTML_LEN_STR HTML_LEN

; Linux x86-64 system call numbers
%define SYS_READ        0
%define SYS_WRITE       1
%define SYS_CLOSE       3
%define SYS_SOCKET      41
%define SYS_ACCEPT      43
%define SYS_BIND        49
%define SYS_LISTEN      50
%define SYS_SETSOCKOPT  54
%define SYS_EXIT        60

global _start

section .data

; The full HTTP response: headers, a blank line, then the page
response:
    db "HTTP/1.1 200 OK", 13, 10
    db "Content-Type: text/html; charset=utf-8", 13, 10
    db "Content-Length: ", HTML_LEN_STR, 13, 10
    db "Connection: close", 13, 10
    db 13, 10
    db HTML
response_len equ $ - response

startup_msg:     db "Listening on http://localhost:8080", 10
startup_msg_len  equ $ - startup_msg

error_msg:       db "Could not start server (is port 8080 already in use?)", 10
error_msg_len    equ $ - error_msg

; struct sockaddr_in: family (AF_INET = 2), port 8080 in network byte order,
; address 0.0.0.0 (all interfaces), then 8 bytes of padding
sockaddr:
    dw 2
    dw 0x901F               ; 8080 = 0x1F90, bytes swapped for network order
    dd 0
    dq 0
sockaddr_len     equ $ - sockaddr

one:             dd 1       ; value for SO_REUSEADDR

section .bss
request_buf:     resb 2048  ; the browser's request is read here and ignored

section .text

_start:
    ; server_fd = socket(AF_INET, SOCK_STREAM, 0)
    mov rax, SYS_SOCKET
    mov rdi, 2
    mov rsi, 1
    xor rdx, rdx
    syscall
    test rax, rax
    js fail
    mov r12, rax                ; r12 = server socket

    ; setsockopt(server_fd, SOL_SOCKET, SO_REUSEADDR, &one, 4)
    mov rax, SYS_SETSOCKOPT
    mov rdi, r12
    mov rsi, 1
    mov rdx, 2
    lea r10, [rel one]
    mov r8, 4
    syscall

    ; bind(server_fd, &sockaddr, 16)
    mov rax, SYS_BIND
    mov rdi, r12
    lea rsi, [rel sockaddr]
    mov rdx, sockaddr_len
    syscall
    test rax, rax
    js fail

    ; listen(server_fd, 10)
    mov rax, SYS_LISTEN
    mov rdi, r12
    mov rsi, 10
    syscall
    test rax, rax
    js fail

    ; write(1, startup_msg, len)
    mov rax, SYS_WRITE
    mov rdi, 1
    lea rsi, [rel startup_msg]
    mov rdx, startup_msg_len
    syscall

.serve:
    ; client_fd = accept(server_fd, NULL, NULL)
    mov rax, SYS_ACCEPT
    mov rdi, r12
    xor rsi, rsi
    xor rdx, rdx
    syscall
    test rax, rax
    js .serve                   ; on error, just try again
    mov r13, rax                ; r13 = client socket

    ; read(client_fd, request_buf, 2048)  - we don't need the contents
    mov rax, SYS_READ
    mov rdi, r13
    lea rsi, [rel request_buf]
    mov rdx, 2048
    syscall

    ; write(client_fd, response, response_len)
    mov rax, SYS_WRITE
    mov rdi, r13
    lea rsi, [rel response]
    mov rdx, response_len
    syscall

    ; close(client_fd)
    mov rax, SYS_CLOSE
    mov rdi, r13
    syscall

    jmp .serve                  ; wait for the next visitor

fail:
    mov rax, SYS_WRITE
    mov rdi, 2
    lea rsi, [rel error_msg]
    mov rdx, error_msg_len
    syscall

    mov rax, SYS_EXIT
    mov rdi, 1
    syscall
