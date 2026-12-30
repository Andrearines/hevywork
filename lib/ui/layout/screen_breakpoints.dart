enum ScreenClass {
  phone,
  tablet,
}

enum WindowSizeClass {
  compact,
  medium,
  expanded,
  large,
}

const double kTabletBreakpoint = 600.0;
const double kContentMaxWidth = 640.0;

const double kMediumBreakpoint = 600.0;
const double kExpandedBreakpoint = 900.0;
const double kLargeBreakpoint = 1200.0;

const double kWideContentMaxWidth = 1280.0;
const double kReadingMaxWidth = 720.0;
const double kNavRailWidth = 76.0;
const double kSideNavWidth = 220.0;

ScreenClass screenClassOf(double width) =>
    width < kTabletBreakpoint ? ScreenClass.phone : ScreenClass.tablet;

double horizontalMarginOf(ScreenClass screenClass) =>
    screenClass == ScreenClass.phone ? 16.0 : 24.0;

double gutterOf(ScreenClass screenClass) =>
    screenClass == ScreenClass.phone ? 12.0 : 16.0;

WindowSizeClass windowSizeClassOf(double width) {
  if (width < kMediumBreakpoint) return WindowSizeClass.compact;
  if (width < kExpandedBreakpoint) return WindowSizeClass.medium;
  if (width < kLargeBreakpoint) return WindowSizeClass.expanded;
  return WindowSizeClass.large;
}

double adaptiveMarginOf(WindowSizeClass sizeClass) => switch (sizeClass) {
  WindowSizeClass.compact => 16.0,
  WindowSizeClass.medium => 24.0,
  WindowSizeClass.expanded => 28.0,
  WindowSizeClass.large => 32.0,
};

double adaptiveGutterOf(WindowSizeClass sizeClass) => switch (sizeClass) {
  WindowSizeClass.compact => 12.0,
  WindowSizeClass.medium => 16.0,
  WindowSizeClass.expanded => 20.0,
  WindowSizeClass.large => 20.0,
};

int gridColumnsOf(WindowSizeClass sizeClass) => switch (sizeClass) {
  WindowSizeClass.compact => 1,
  WindowSizeClass.medium => 2,
  WindowSizeClass.expanded => 2,
  WindowSizeClass.large => 3,
};
