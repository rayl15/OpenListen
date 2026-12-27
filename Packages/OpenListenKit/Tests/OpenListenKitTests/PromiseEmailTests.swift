import Foundation
@testable import OpenListenAI
@testable import OpenListenConnectors
import Testing

@Suite struct PromiseEmailTests {
    @Test func emailPromises() {
        for task in ["Send Priya the tickets", "Email Sam the deck", "Share the link with Ana", "Forward the invoice to Ravi",
                     "Send over the slides", "Slides bhej dunga", "Mail the report to the team"] {
            #expect(PromiseEmail.looksLikeEmail(task), "\(task)")
        }
        for task in ["Send Priya the money", "Call Sam tomorrow", "Text Ana the address", "WhatsApp him the photos",
                     "Book the tickets", "Pick up the kids", "Send flowers to Mom", "Pay the electricity bill", "Kal dunga"] {
            #expect(!PromiseEmail.looksLikeEmail(task), "\(task)")
        }
    }

    @Test func attachmentsAndLinks() {
        #expect(PromiseEmail.attachment(in: "Send Priya the tickets") == "the tickets")
        #expect(PromiseEmail.attachment(in: "Email Sam about Friday") == nil)
        #expect(PromiseEmail.needsLink("Share the link with Ana"))
    }

    @Test func whoItsTo() {
        #expect(PromiseEmail.recipient(task: "Send Priya the tickets", names: ["Me", "Priya Nair", "Sam"]) == "Priya Nair")
        #expect(PromiseEmail.recipient(task: "Send the deck", names: ["Me", "Sam"]) == "Sam") // the one other person
        #expect(PromiseEmail.recipient(task: "Send the deck", names: ["Me", "Sam", "Ana"]) == nil) // can't tell
        #expect(PromiseEmail.recipient(task: "Send Ravi the notes", names: ["Me", "Speaker 2"]) == "Ravi") // named, not a speaker
        #expect(PromiseEmail.recipient(task: "Send the notes to Him", names: ["Me", "Speaker 2"]) == nil)
    }

    @Test func findsTheirAddress() {
        let headers = [
            "Priya Nair <priya.nair@example.com>", "Me <me@example.com>, Priya Nair <priya.nair@example.com>",
            "\"Nair, Priya\" <pnair@work.example>", "Priya Updates <noreply@shop.example>", "Sam Lee <sam@example.com>",
            "priya.k@other.example",
        ]
        let found = PromiseEmail.contacts(named: "Priya", in: headers, excluding: "me@example.com")
        #expect(found.first?.address == "priya.nair@example.com") // most frequent
        #expect(found.map(\.address).contains("pnair@work.example")) // "Nair, Priya": the name matches
        #expect(found.map(\.address).contains("priya.k@other.example"))
        #expect(!found.map(\.address).contains("noreply@shop.example"))
        #expect(PromiseEmail.contacts(named: "Priya Nair", in: headers, excluding: nil).map(\.address).contains("priya.k@other.example") == false)
    }

    @Test func parsesAddressLists() {
        let parsed = PromiseEmail.parseAddresses("\"Nair, Priya\" <p@x.com>, sam@y.com, Ana <ana@z.com>")
        #expect(parsed.map(\.1) == ["p@x.com", "sam@y.com", "ana@z.com"])
        #expect(parsed[0].0 == "Nair, Priya")
    }

    @Test func flagsWhatWasntSaid() {
        let source = "Send Priya the tickets. I'll send you the tickets tonight."
        #expect(PromiseEmail.unsaid(in: "Here are the tickets, as promised.", source: source).isEmpty)
        #expect(PromiseEmail.unsaid(in: "Here are the tickets for Friday at 7.", source: source) == ["friday", "7"])
        #expect(PromiseEmail.unsaid(in: "Sending them tomorrow.", source: "kal bhej dunga tickets").isEmpty) // kal = tomorrow
    }

    @Test func placeholderAboveOneClosing() {
        #expect(PromiseDrafter.inserting("[attach the deck]", beforeClosingOf: "Here it is.\n\nThanks.\n\nBest")
            == "Here it is.\n\n[attach the deck]\n\nBest")
        #expect(PromiseDrafter.inserting("[paste the link]", beforeClosingOf: "Here it is.") == "Here it is.\n\n[paste the link]")
    }

    @Test func draftFromAScriptedWriter() async throws {
        let writer = ScriptedProvider([.assistant("Subject: Tickets for Saturday\n\nHi Priya,\n\nAs promised, here are the tickets.\n\nThanks")])
        let draft = try await PromiseDrafter(writer: writer).draft(task: "Send Priya the tickets", quote: "I'll send you the tickets",
                                                                   context: "Me: I'll send you the tickets tonight.", to: "Priya Nair <priya@example.com>")
        #expect(draft.subject == "Tickets for Saturday")
        #expect(draft.body == "Hi Priya,\n\nAs promised, here are the tickets.\n\n[attach the tickets]\n\nThanks")
        #expect(draft.unsaid == ["saturday"])
    }
}

/// Apple's real model writing drafts for invented promises. Opt in:
/// OPENLISTEN_APPLE_MODEL=1 swift test --filter PromiseDraftLive
@Suite(.enabled(if: ProcessInfo.processInfo.environment["OPENLISTEN_APPLE_MODEL"] == "1"), .serialized)
struct PromiseDraftLiveTests {
    static let promises: [(task: String, quote: String, context: String, to: String)] = [
        ("Send Priya the tickets", "I'll send you the tickets tonight", "Priya: Did you book the concert?\nMe: Yes, I'll send you the tickets tonight.", "Priya Nair <priya@example.com>"),
        ("Email Sam the deck", "I'll email you the deck after this", "Sam: Can I see the slides from today?\nMe: Sure, I'll email you the deck after this.", "Sam Lee <sam@example.com>"),
        ("Share the link with Ana", "let me share the link with you", "Ana: Where's the signup form?\nMe: Let me share the link with you.", "Ana Gomez <ana@example.com>"),
        ("Forward the invoice to Ravi", "I'll forward the invoice to you", "Ravi: Accounts still haven't got the March invoice.\nMe: I'll forward the invoice to you today.", "Ravi Kumar <ravi@example.com>"),
        ("Send the report to Meera", "report kal bhej dunga", "Meera: Report ka kya hua?\nMe: Report kal bhej dunga.", "Meera Shah <meera@example.com>"),
        ("Email Tom about moving the review", "I'll email you about moving the review", "Tom: Wednesday is bad for me.\nMe: OK, I'll email you about moving the review.", "Tom Baker <tom@example.com>"),
        ("Send Leila the photos", "I'll send you the photos from the trip", "Leila: The trip was so fun!\nMe: I'll send you the photos from the trip.", "Leila <leila@example.com>"),
        ("Send Dev the contract", "I'll send over the contract by Friday", "Dev: We're ready to sign.\nMe: Great, I'll send over the contract by Friday.", "Dev Patel <dev@example.com>"),
    ]

    @Test(arguments: 0..<promises.count)
    func drafts(_ index: Int) async throws {
        let p = Self.promises[index]
        let draft = try await PromiseDrafter(writer: AppleOnDeviceProvider()).draft(task: p.task, quote: p.quote, context: p.context, to: p.to)
        print("DRAFT \(p.task)\nSubject: \(draft.subject)\n\(draft.body)\n  unsaid: \(draft.unsaid)\n")
        let first = GmailRecipes.displayName(p.to).split(separator: " ").first!
        #expect(draft.body.hasPrefix("Hi \(first),"))
        #expect(!draft.body.lowercased().contains("subject:"))
        #expect(!draft.subject.isEmpty && draft.subject.count < 80)
        #expect(!draft.body.lowercased().contains("is bad for me"), "repeated the other person's words as the user's")
        if let thing = PromiseEmail.attachment(in: p.task) { #expect(draft.body.contains("[attach \(thing)]")) }
        #expect(draft.unsaid.isEmpty, "added details nobody said: \(draft.unsaid)")
    }
}
