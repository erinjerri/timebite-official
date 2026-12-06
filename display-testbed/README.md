# TimeBite Display testbed architecture

This is intentionally not an iOS target and does not import DAT/MWDAT. It defines the three permitted Display capabilities—AM/PM/Total ring, create action, and play/pause timer—against the existing canonical activity projection.

`TIMEBITE_DISPLAY_ENABLED` is off unless explicitly set to `true`. The `MockDisplaySession` is the testbed seam to replace only in a separate DAT wiring branch after the glasses are paired, Developer Mode is enabled, and Erin provides the Wearables Developer Center registration values (MetaAppID, ClientToken, TeamID). No values are embedded here.
