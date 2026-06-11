//
//  AtheraVerseApp.swift
//  AtheraVerse
//
//  Created by Tevin smith on 6/10/26.
//

import SwiftUI
import CoreData

@main
struct AtheraVerseApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
