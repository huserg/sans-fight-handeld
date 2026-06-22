-- Ordered fight script: one entry per turn.
-- event:   nil | "spare_offer" | "final"
-- speaker: "narrator" | "sans"
--
--   "narrator" lines are the BTS CombatZone.InfoText (white "* ..." box drawn
--   inside the combat zone, NOT a speech bubble above Sans).
--   "sans" lines use the speech bubble above Sans.
--   All current between-turn lines are narrator InfoText transcribed verbatim
--   from ../Event sheets/Battle.xml. The field is explicit on every entry for
--   clarity and future extension.
--
-- Dialogue strings are the original Bad Time Simulator between-turn InfoText,
-- gated on the SansLegs.HitAttempts dodge counter; mapped to turns:
--   HitAttempts 0 (KR 0) -> sans_bonegap1   "sins crawling"
--   first phase flavor    -> sans_bluebone   "bad time"
--   HitAttempts 13        -> sans_spare      "taking a break"
--   HitAttempts 15        -> sans_multi1     "REAL battle"
--   HitAttempts 19        -> sans_bonestab2  "best use of time"
--   HitAttempts 20        -> sans_randomblaster2 "really tired"
--   HitAttempts 21        -> sans_boneslidev "preparing something"
--   HitAttempts 22        -> sans_multi3     "special attack"
return {
    { attack = "sans_intro",               dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_bonegap1",            dialogue = "* You felt your sins crawling\n  on your back.",            speaker = "narrator" },
    { attack = "sans_bluebone",            dialogue = "* You feel like you're going to\n  have a bad time.",       speaker = "narrator" },
    { attack = "sans_bonegap2",            dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_platforms1",          dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_platforms2",          dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_platforms3",          dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_platforms4",          dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_platformblaster",     dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_platforms4hard",      dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_bonegap1fast",        dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_boneslideh",          dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_bonegap2",            dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_platformblasterfast", dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_spare",               dialogue = "* Sans is taking a break.",                                  speaker = "narrator", event = "spare_offer" },
    { attack = "sans_multi1",              dialogue = "* The REAL battle finally begins.",                          speaker = "narrator" },
    { attack = "sans_randomblaster1",      dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_multi2",              dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_bonestab1",           dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_bonestab2",           dialogue = "* Reading this doesn't seem\n  like the best use of time.", speaker = "narrator" },
    { attack = "sans_randomblaster2",      dialogue = "* Sans is starting to look\n  really tired.",               speaker = "narrator" },
    { attack = "sans_boneslidev",          dialogue = "* Sans is preparing something.",                             speaker = "narrator" },
    { attack = "sans_multi3",              dialogue = "* Sans is getting ready to\n  use his special attack.",      speaker = "narrator" },
    { attack = "sans_bonestab3",           dialogue = "",                                                           speaker = "narrator" },
    { attack = "sans_final",               dialogue = "",                                                           speaker = "narrator", event = "final" },
}
