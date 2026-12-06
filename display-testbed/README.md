# TimeBite Display testbed architecture

This is intentionally not an iOS target and does not import DAT/MWDAT. It defines the three permitted Display capabilities—AM/PM/Total ring, create action, and play/pause timer—against the existing canonical activity projection.

`TIMEBITE_DISPLAY_ENABLED` is off unless explicitly set to `true`. The `MockDisplaySession` is the testbed seam to replace only in a separate DAT wiring branch after the glasses are paired, Developer Mode is enabled, and Erin provides the Wearables Developer Center registration values (MetaAppID, ClientToken, TeamID). No values are embedded here.

`TimeBiteDisplaySession.swift` is the Swift DAT view/session source, using `MWDATCore`, `MWDATDisplay`, and the existing `TimeBiteCore.CompanionState` projection. It is deliberately outside `TimeBite.xcodeproj`. A separate iOS testbed target must add those SDK products, call `Wearables.configure()` and registration, and feed it the iPhone's companion projection before the Display preview or glasses can render it. Its Create Action callback hands off speech capture to that host; the Display itself has no text entry. No such host target is configured here yet, so this Swift file has not been compiled against DAT or previewed.
