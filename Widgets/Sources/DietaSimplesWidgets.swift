import SwiftUI
import WidgetKit

@main
struct DietaSimplesWidgets: WidgetBundle {
    var body: some Widget {
        PlateWidget()
        TableWidget()
        CupWidget()
        CapsulesWidget()
        DayWidget()
        ReminderWidget()
        DrinkControl()
        EatControl()
    }
}
