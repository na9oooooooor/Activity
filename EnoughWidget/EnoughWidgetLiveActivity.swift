//
//  EnoughWidgetLiveActivity.swift
//  EnoughWidget
//
//  Created by NASER ALALI on 26/11/2026.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct EnoughWidgetAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // Dynamic stateful properties about your activity go here!
        var emoji: String
    }

    // Fixed non-changing properties about your activity go here!
    var name: String
}

struct EnoughWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: EnoughWidgetAttributes.self) { context in
            // Lock screen/banner UI goes here
            VStack {
                Text("Hello \(context.state.emoji)")
            }
            .activityBackgroundTint(Color.cyan)
            .activitySystemActionForegroundColor(Color.black)

        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded UI goes here.  Compose the expanded UI through
                // various regions, like leading/trailing/center/bottom
                DynamicIslandExpandedRegion(.leading) {
                    Text("Leading")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Trailing")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Bottom \(context.state.emoji)")
                    // more content
                }
            } compactLeading: {
                Text("L")
            } compactTrailing: {
                Text("T \(context.state.emoji)")
            } minimal: {
                Text(context.state.emoji)
            }
            .widgetURL(URL(string: "http://www.apple.com"))
            .keylineTint(Color.red)
        }
    }
}

extension EnoughWidgetAttributes {
    fileprivate static var preview: EnoughWidgetAttributes {
        EnoughWidgetAttributes(name: "World")
    }
}

extension EnoughWidgetAttributes.ContentState {
    fileprivate static var smiley: EnoughWidgetAttributes.ContentState {
        EnoughWidgetAttributes.ContentState(emoji: "😀")
     }
     
     fileprivate static var starEyes: EnoughWidgetAttributes.ContentState {
         EnoughWidgetAttributes.ContentState(emoji: "🤩")
     }
}

#Preview("Notification", as: .content, using: EnoughWidgetAttributes.preview) {
   EnoughWidgetLiveActivity()
} contentStates: {
    EnoughWidgetAttributes.ContentState.smiley
    EnoughWidgetAttributes.ContentState.starEyes
}
