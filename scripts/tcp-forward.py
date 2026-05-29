#!/usr/bin/env python3
import socket
import threading
import sys

def forward(src, dst):
    try:
        while True:
            data = src.recv(4096)
            if not data:
                break
            dst.sendall(data)
    except Exception:
        pass
    finally:
        try:
            src.close()
        except:
            pass
        try:
            dst.close()
        except:
            pass

def handle_client(local_conn, remote_port):
    remote_conn = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        remote_conn.connect(('127.0.0.1', remote_port))
        t1 = threading.Thread(target=forward, args=(local_conn, remote_conn), daemon=True)
        t2 = threading.Thread(target=forward, args=(remote_conn, local_conn), daemon=True)
        t1.start()
        t2.start()
    except Exception:
        try:
            local_conn.close()
        except:
            pass

def server(local_port, remote_port):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        s.bind(('0.0.0.0', local_port))
        s.listen(128)
        print(f"Forwarding 0.0.0.0:{local_port} -> 127.0.0.1:{remote_port}")
        while True:
            local_conn, addr = s.accept()
            handle_client(local_conn, remote_port)
    except Exception as e:
        print(f"Error on port {local_port}: {e}")
        sys.exit(1)

if __name__ == '__main__':
    if len(sys.argv) < 3:
        print("Usage: tcp-forward.py <local_port> <remote_port>")
        sys.exit(1)
    local_p = int(sys.argv[1])
    remote_p = int(sys.argv[2])
    server(local_p, remote_p)
