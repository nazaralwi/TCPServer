//
//  main.swift
//  TCPServer
//
//  Created by Macintosh on 25/10/25.
//

import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

let serverPort: UInt16 = 8080

let serverSocket = socket(AF_INET, SOCK_STREAM, 0)
guard serverSocket >= 0 else {
    fatalError("Failed to create socket")
}

var yes: Int32 = 1
setsockopt(serverSocket, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))

var address = sockaddr_in(
    sin_len: 0,
    sin_family: sa_family_t(AF_INET),
    sin_port: serverPort.bigEndian,
    sin_addr: in_addr(s_addr: INADDR_ANY.bigEndian),
    sin_zero: (0,0,0,0,0,0,0,0)
)

let bindResult = withUnsafePointer(to: &address) {
    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        bind(serverSocket, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
    }
}

guard bindResult >= 0 else {
    fatalError("Failed to bind socket")
}

guard listen(serverSocket, 10) >= 0 else {
    fatalError("Failed to listen socket")
}

print("Server is running at http://localhost:\(serverPort)")

while true {
    var clientAddr = sockaddr()
    var clientLen: socklen_t = socklen_t(MemoryLayout<sockaddr>.size)
    let clientSocket = accept(serverSocket, &clientAddr, &clientLen)

    if clientSocket >= 0 {
        DispatchQueue.global().async {
            var buffer = [UInt8](repeating: 0, count: 1024)
            let received = recv(clientSocket, &buffer, buffer.count, 0)
            if received > 0 {
                var request = String(bytes: buffer[..<received], encoding: .utf8) ?? ""

                while !request.contains("\r\n\r\n") {
                    let moreReceived = recv(clientSocket, &buffer, buffer.count, 0)
                    if moreReceived > 0 {
                        request += String(bytes: buffer[..<moreReceived], encoding: .utf8) ?? ""
                    } else {
                        break
                    }
                }

                print("Received request:\n\(request)")

                var contentLength = 0
                if let range = request.range(of: "Content-Length: ") {
                    let sub = request[range.upperBound...]
                    if let endOfLine = sub.firstIndex(of: "\r\n") {
                        let lengthString = sub[..<endOfLine]
                        contentLength = Int(lengthString.trimmingCharacters(in: .whitespaces)) ?? 0
                    }
                }

                let parts = request.split(separator: "\r\n\r\n", maxSplits: 1, omittingEmptySubsequences: false)
                var body = parts.count > 1 ? String(parts[1]) : ""

                let bodyBytesNeeded = contentLength - body.utf8.count
                if bodyBytesNeeded > 0 {
                    var extraBuffer = [UInt8](repeating: 0, count: bodyBytesNeeded)
                    let extraRead = recv(clientSocket, &extraBuffer, extraBuffer.count, 0)
                    if extraRead > 0 {
                        body += String(bytes: extraBuffer[..<extraRead], encoding: .utf8) ?? ""
                    }
                }
                print("Body is: \(body)")
            }
            close(clientSocket)
        }
    }
}

close(serverSocket)
