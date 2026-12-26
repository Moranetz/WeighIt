# Reckon

[![iOS CI](https://github.com/Moranetz/WeighIt/actions/workflows/ios-ci.yml/badge.svg)](https://github.com/Moranetz/WeighIt/actions/workflows/ios-ci.yml)
[![Android CI](https://github.com/Moranetz/WeighIt/actions/workflows/android-ci.yml/badge.svg)](https://github.com/Moranetz/WeighIt/actions/workflows/android-ci.yml)

A decision app that ranks your ideas by what counts against them.

Say a startup's launch is all over your feed. Do people want it, or is the founder's circle doing the posting? You list the explanations, add what you know, and rate each fact against each explanation. The one with the fewest strikes goes first. "Three of ten strangers came back in week two" matters. "Everyone is talking about it" fits every explanation, so it doesn't help you choose.

That example is in the app. There's one for a founder too: why did our launch underperform?

The method is Analysis of Competing Hypotheses, which Richards Heuer developed at the CIA.

## What it does

An idea nobody has checked has nothing against it, so it used to come first. Now the top idea needs at least half the evidence rated before the app will name it. If two ideas have the same number of strikes, it tells you they're tied.

It marks the facts that fit every idea equally, because those can't help you decide. If one idea's ratings all point the same way, it nudges you to look for something that breaks the pattern.

You can set a date to come back. The app reminds you, and you record whether you were right.

Boards stay on your phone, and you can export one as text.

## Run it

**iPhone:** open `WeighIt.xcodeproj` in Xcode and run it on iOS 17 or later.

**Android:** open `android-app` in Android Studio. This version is older. It still ranks by total score, so it can still put an unchecked idea first.

## Where to look

[Models.swift](WeighIt/Models.swift) has the ranking and the examples. [MatrixView.swift](WeighIt/MatrixView.swift) is the grid where you rate, and [ResultsView.swift](WeighIt/ResultsView.swift) is the verdict.

The project was first called WeighIt, and the code still uses that name.

All rights reserved. You can read the code, but please ask before you reuse it.
