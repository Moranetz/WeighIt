# Reckon

[![iOS CI](https://github.com/Moranetz/WeighIt/actions/workflows/ios-ci.yml/badge.svg)](https://github.com/Moranetz/WeighIt/actions/workflows/ios-ci.yml)
[![Android CI](https://github.com/Moranetz/WeighIt/actions/workflows/android-ci.yml/badge.svg)](https://github.com/Moranetz/WeighIt/actions/workflows/android-ci.yml)

The idea nobody has checked usually looks like the strongest one.

A startup is all over your feed. Maybe strangers love it. Maybe 26 of the first 40 posts came from staff, investors and friends. You list the explanations, add what you know, and mark what each fact does to each explanation. The one with the least against it comes first.

That rule had a hole. An explanation you'd never tested had nothing against it, so it won. Add a blank idea to one of the app's own examples and it used to take first place. The iPhone version now needs at least half the evidence rated before it names a leader. The Android version still has the old problem.

The app also points out facts that fit every explanation, such as "everyone is talking about it". And it asks how sure you are and when to check back, because a good argument on the day can still turn out wrong. It can't tell whether you left out the true explanation.

The method is Analysis of Competing Hypotheses, which Richards Heuer developed at the CIA.

## What it does

If two ideas have the same number of strikes, it tells you they're tied.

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
