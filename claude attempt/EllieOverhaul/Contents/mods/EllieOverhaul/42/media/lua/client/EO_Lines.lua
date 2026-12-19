-- Ellie Overhaul: one-liners (barks), work comments, first-days reactions and quick gift thanks.
EllieOverhaul = EllieOverhaul or {}
local EO = EllieOverhaul

-- Short reactions: IGUI_WP_GF_Bark_<Kind>_<n>
EO.Bark = {
    Follow = { "Right behind you.", "Lead the way.", "On it.", "Yeah, yeah, I'm coming." },
    Wait = { "Fine. I'll hold down the fort.", "Staying put. Don't take forever.", "Waiting. Don't die." },
    Home = { "Heading back. Try to keep up.", "I'll keep the home fires burning. Metaphorically." },
    Bedtime = { "Okay, bed. I'm not arguing.", "Sleep sounds good. Just don't snore.", "Night. If you need me, shout.",
        "Lights out. I'll pretend I'm not scared of the dark.", "Alright, I'm done. Goodnight.", "Bed time. For real this time." },
    Morning = { "Morning. Don't talk to me yet.", "Up and at 'em. Or just up.", "New day, same mess.",
        "Coffee. I need coffee.", "Sun's out. Let's not die today.", "Rise and shine. Mostly rise." },
    PlayerDown = { "Hey! Hey, get up!", "No no no, stay with me!", "Don't you dare! Get up!",
        "Come on, come on, come on!", "You're not done yet, get up!", "Stay awake! Look at me!" },
    PlayerDied = { "No. No, no, no...", "Don't leave me out here.", "You idiot. You absolute idiot.",
        "Please... come on.", "I can't do this alone.", "Not you too." },
    Retreat = { "Fall back! Now!", "Too many, back up!", "Run, run, run!", "Out of here, go go go!" },
    Surrounded = { "They're everywhere!", "We're boxed in!", "Shit, we need an exit!", "Find a gap, now!" },
    Hurt = { "Ow! Dammit!", "That hurt, you jerk!", "Okay, now I'm mad." },
    Kill = { "Got it.", "One less.", "Stay down.", "Nailed it." },
    NotNow = { "Not now, you see them too, right?", "Seriously? Zombies. Later." },
    Weapon = { "Oh, nice. This'll do.", "Okay. I like this.", "Now we're talking." },
    Arrows = { "Thanks, I'll make every one count.", "More arrows. Perfect." },
    NoArrows = { "I'm out of arrows.", "Empty quiver. Awkward." },
    ChoreBody = { "Ugh. Cleaning up. This is the worst part.", "Moving the body. Don't look.", "Someone's gotta do it. Apparently me." },
    ChoreClean = { "Cleaning. Because I'm a domestic goddess.", "Scrubbing. Yay." },
    ChoreFire = { "Time to play with fire.", "Fire stuff. Stay back." },
    FireLit = { "Fire's going. You're welcome.", "There. Toasty." },
    FireGather = { "Gathering wood. Stay put.", "I'll grab some firewood." },
    FireNoFire = { "No fire here. Weird.", "There's nothing to burn. Literally." },
    FireFull = { "Fire's already stacked. Show-off.", "Plenty of wood in there." },
    FireNoWood = { "We're out of wood. Great.", "Nothing to burn. Fantastic." },
    ChoreCook = { "I'm cooking. Don't expect miracles.", "Chef Ellie, at your service." },
    ChoreUnload = { "Unloading. My arms hate me.", "Dropping this stuff off." },
    ChoreForage = { "Going to scavenge. Be right back.", "Time to forage. Wish me luck.", "Looking for snacks. And trouble." },
    ChoreNothing = { "Nothing to do. Suspicious.", "All done. I'm too good." },
    HelpWork = { "Need a hand?", "Let me help.", "I got this part." },
    Carry = { "Okay, I'll carry that.", "Hand it over." },
    CarryFull = { "I can't carry anymore.", "My bag's full. I'm a pack mule, not a magician." },
    CarryReturn = { "Here, your stuff back.", "Returning your things. You're welcome." },
    Task_auto = { "Alright, I'll do what needs doing.", "Auto mode. Got it." },
    Task_tidy = { "Tidying up. Domestic Ellie, activate.", "Putting things where they belong." },
    Task_forage = { "Foraging it is.", "I'll look for useful stuff." },
    Task_cook = { "Cooking. Pray for us.", "Dinner, coming up." },
    Task_clean = { "Cleaning. Fine.", "I'll scrub things. Happily." },
    Task_fire = { "Fire duty. My favorite.", "I'll keep the fire alive." },
    Task_rest = { "Resting. Finally.", "A break. Don't mind if I do." },
    RuleTidyOff = { "Leaving everything where it is.", "Okay. No tidying." },
    RuleTidyOn = { "Tidying it is. Messy folks beware.", "Okay. I'll put things away." },
    RuleJunkOff = { "Tossing the junk. Good riddance.", "Okay. Junk goes." },
    RuleJunkOn = { "Keeping the junk. Never know when you'll need it.", "Okay. I'll hoard it all." },
}

-- Comments while you work: IGUI_WP_GF_Work_<Kind>_<n>
EO.Work = {
    Build = { "Measure twice, cut once. Or just wing it.", "Is it supposed to wobble like that?", "Careful. If that falls on you, I'm laughing first.",
        "Look at you, building things. Very responsible." },
    Dismantle = { "Break it down. I like this part.", "Wow. Destruction. My favorite.", "Careful, don't take the whole house down.",
        "That's one way to redecorate." },
    Craft = { "Crafting! Do I get to help?", "Look at you, all inventive.", "If it blows up, I was never here.",
        "That looks almost useful." },
    Mechanic = { "I have no idea what any of that does, but keep going.", "Careful. Cars bite.", "You sure you know what you're doing?",
        "Do I hand you wrenches or stay out of the way?" },
    Garden = { "A garden. We're basically farmers now.", "I'll cheer you on from here. Supportively.", "Dirt. Everywhere. Delightful.",
        "Grow, little vegetables. Grow." },
    Chop = { "Timber! Okay, no, don't say it.", "Nice swing. Just don't hit me.", "Lumberjack vibes. Very impressive." },
    Medical = { "Don't look at it. Just don't look.", "Gentle, gentle! Ow, I felt that.", "Okay, I'm here. Breathe." },
    Sew = { "I'm terrible at sewing. Keep going.", "Patching up the world, one hole at a time." },
    Fire = { "Fire. Warm. Good.", "Don't set yourself on fire. Please.", "Handy with the flames, huh." },
    Corpse = { "Yeah, no. I'll hold the shovel.", "Gross. But necessary." },
    Butcher = { "This is the grossest part of the job.", "Don't get any on me." },
    Clean = { "Scrub, scrub, scrub.", "You're making the apocalypse look good." },
    Generator = { "If that goes boom, I'm blaming you.", "Please work, please work, please work." },
}

-- First days of a new game: IGUI_WP_GF_Arc_<Kind>_<n>
EO.Arc = {
    SeeFirst = { "Hold up. Someone's out there. And they look... wrong.", "Is that one of them? Looks different from what I'm used to.",
        "Nope, not a person. Stay quiet.", "Hey, get behind me. That doesn't look friendly." },
    CloseFirst = { "Back up, back up. Don't let it touch you.", "Too close. Move.", "Get away from it!", "It's coming this way, go!" },
    Sorry = { "Down, come on, go down!", "Stay back!", "Get away from us!", "Ugh. Not today." },
    Realize = { "These ones are slow. That's... different.", "They don't even run. Weird.", "Okay, so no sprinters. I can work with that.",
        "Huh. Easier than I thought." },
    Doubt = { "Another one. They just keep coming.", "That's a lot of dead guys for one street.", "Shit. Does this ever end?",
        "I'm good with this. I think." },
    Accept = { "Alright. I get the rules. Hit hard, don't get bit, repeat.", "Fine. We fight. We win.",
        "I'm good. Let's keep going.", "Yeah. This is how it's gonna be." },
    PlayerKill = { "Hey, nice one. You've done that before.", "Wow. Okay. Impressive.", "Good hit. Keep that up.",
        "That's one for you. Don't brag." },
}

-- Quick thank-you when a gift is handed over with zombies nearby (exactly 3 lines: the game picks 1-3).
EO.GiftQuick = { "Thanks. Seriously. Later.", "Got it. Appreciate it.", "Cool. Zombies first. I'll check it out later." }
