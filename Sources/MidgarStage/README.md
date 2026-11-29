# MidgarStage

On iPhone, iPad and Apple TV: a Metal surface that holds a ProMotion display at 120 while the app builds itself underneath: `MidgarStageView` draws an app's `MidgarStageScene` on a thread of its own from a `CAMetalDisplayLink` asked for one rate and no range (a range settles on 80 as soon as anything animates over the layer), rests at 30 when the scene says nothing moves, and logs its pacing (`<label> in flight: ... fps of ... asked, ... late`). `MidgarCurtain` raises a stage in a window above the app's and fades it away at the display's full rate; `UIView.fadeAtFullRate` is the fade to use over a stage.

The rules behind it were measured on Solar Beam's opening and Master of Flags' globe (memory `promotion-single-rate-display-link`): the display is uneven for about 0.7 s after an app's first frame, so a scene holds its fast motion until `MidgarStageTick.onTimeRun` shows a steady run; shaders are compiled with the app; `CADisableMinimumFrameDurationOnPhone` must be in the app's Info.plist or a single 120 runs at 60.

Used by Double Kick's opening. Solar Beam's opening predates it and still carries its own copy (`SolarBeamOpening`).
