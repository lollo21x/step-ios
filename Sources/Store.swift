import FirebaseFirestore

struct Player: Identifiable {
    let id: String, name: String, code: String, score: Int, friends: [String], color: Int, pattern: String
    init(_ d: DocumentSnapshot) {
        id = d.documentID
        name = d["name"] as? String ?? "Giocatore"
        code = d["code"] as? String ?? ""
        score = d["score"] as? Int ?? 0
        friends = d["friends"] as? [String] ?? []
        color = d["color"] as? Int ?? 0
        pattern = d["pattern"] as? String ?? ""
    }
}

enum Store {
    static var db: Firestore { Firestore.firestore() }
    static func user(_ id: String) -> DocumentReference { db.collection("users").document(id) }

    static func createProfile(uid: String, name: String) async throws {
        try await user(uid).setData(["name": String(name.prefix(20)), "code": String(uid.prefix(8)), "score": 0, "friends": [String]()])
    }

    // Idempotente: le celle già possedute vengono ignorate, quindi si può ripetere dopo un errore
    static func conquer(_ cells: [Cell], uid: String) async throws -> Int {
        var total = 0
        for start in stride(from: 0, to: cells.count, by: 200) {
            let chunk = cells[start..<min(start + 200, cells.count)]
            let gained = try await db.runTransaction { t, errorPointer -> Any? in
                var lost: [String: Int] = [:]
                var taken: [Cell] = []
                for c in chunk {
                    do {
                        let owner = try t.getDocument(db.collection("cells").document(c.id))["owner"] as? String
                        if owner == uid { continue }
                        if let owner { lost[owner, default: 0] += 1 }
                        taken.append(c)
                    } catch { errorPointer?.pointee = error as NSError; return nil }
                }
                for c in taken { t.setData(["owner": uid, "y": c.y, "x": c.x], forDocument: db.collection("cells").document(c.id)) }
                for (id, n) in lost { t.updateData(["score": FieldValue.increment(Int64(-n))], forDocument: user(id)) }
                t.updateData(["score": FieldValue.increment(Int64(taken.count))], forDocument: user(uid))
                return taken.count
            }
            total += gained as? Int ?? 0
        }
        return total
    }

    static func saveRun(uid: String, distance: Double, seconds: Double, cells: Int) {
        user(uid).collection("runs").addDocument(data: ["distance": distance, "seconds": seconds, "cells": cells, "date": FieldValue.serverTimestamp()])
    }

    static func publish(uid: String, cells: Int) async throws {
        let name = Player(try await user(uid).getDocument()).name
        try await db.collection("events").addDocument(data: ["uid": uid, "name": name, "cells": cells, "date": FieldValue.serverTimestamp()])
    }

    static func saveStyle(uid: String, color: Int, pattern: String) {
        user(uid).updateData(["color": color, "pattern": pattern])
    }
    static func request(code: String, uid: String) async throws -> String {
        let found = try await db.collection("users").whereField("code", isEqualTo: code).limit(to: 1).getDocuments()
        guard let other = found.documents.first, other.documentID != uid else { return "Codice non trovato." }
        let me = Player(try await user(uid).getDocument())
        if me.friends.contains(other.documentID) { return "Siete già amici." }
        try await db.collection("requests").document("\(uid)_\(other.documentID)").setData(["from": uid, "to": other.documentID, "name": me.name])
        return "Richiesta inviata."
    }
    static func answer(from: String, uid: String, accept: Bool) async throws {
        let batch = db.batch()
        if accept {
            batch.updateData(["friends": FieldValue.arrayUnion([from])], forDocument: user(uid))
            batch.updateData(["friends": FieldValue.arrayUnion([uid])], forDocument: user(from))
        }
        batch.deleteDocument(db.collection("requests").document("\(from)_\(uid)"))
        try await batch.commit()
    }
}
