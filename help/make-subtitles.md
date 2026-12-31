name: Make and translate subtitles
group: Watching
title: Make and translate subtitles
search: Make subtitles for a film on your Mac, or translate them, free and offline
line: In your language, made on your Mac.
lede: No subtitles in your language? Your Mac writes them. It translates the ones the film has, or listens to what’s said.
also: generate auto automatic transcribe transcription ai whisper translate translation speech captions
about: Tunnel for Mac makes subtitles on your Mac: it translates a film’s own subtitles or listens to the film with Apple’s speech models. Free, private, no account.
---
film: make | A film has only Spanish subtitles. One click on Make Subtitles in English, and English ones take their place

## One click

1. **Click the speech bubble** in the bar.
2. **Choose [[Make Subtitles in English]].** Instead of English it says your Mac’s language.
3. **Go on watching.** The panel says how far it is, with [[Stop]] beside it. The subtitles come up by themselves when they’re ready.

They’re kept for that film. Next time they’re in the list with the others.

## What your Mac does

Tunnel takes the better way by itself:

- **The film has subtitles in another language:** it translates those. That’s the best way, as people wrote them.
- **It has none:** it listens to the film and writes down what’s said. If that isn’t your language, it translates it.

> The first time, macOS may ask to download a language. It comes from Apple, once, and stays on your Mac. The film never leaves it.

## Good to know before you rely on them

A machine wrote these, so expect mistakes: in names, when people talk over each other, and under loud music. Translations of subtitles that people wrote are clearly better than subtitles made by listening.

In the list you always see where subtitles come from: [[Made on this Mac]], or [[Translated from Spanish on this Mac]].

= The details | What’s used, where it’s kept, and what it can’t do.

## Which subtitles it translates

Subtitles in English come first, because translations from English turn out best. Then those in the language spoken, then any other. A file beside the film goes before the film’s own.

Two kinds can’t be translated: subtitles that are pictures, as on Blu-rays and DVDs, and those that only cover the parts in another language.

## How it listens

Apple’s speech recognition does the work, on your Mac. Tunnel hands it the sound track you’ve chosen, in the language the film says it speaks. From the times of the words it makes lines one can read: at most two rows of 42 letters, never longer than six seconds, broken where people pause.

For languages the newer recognition doesn’t know, Tunnel uses the one behind macOS’s dictation. It hears less well.

## How it translates

Translation is macOS’s own too, the same as in Safari. Lines that belong to one sentence are translated together and shared out again, so a sentence isn’t torn apart.

## Where they’re kept

As ordinary `.srt` files in Tunnel’s own folder, never beside your film:

`~/Library/Application Support/app.tunnel.Tunnel/Subtitles`

= If something isn’t right

? Tunnel says it can’t listen to that language yet.
Apple has no speech recognition for it on the Mac. If the film has subtitles in any other language, Tunnel can translate those instead.

? Nothing happens after I click.
macOS may be asking to download a language: look for its window. You have to be online for that, once.

? It wrote the subtitles in the wrong language.
The film’s sound may be labelled wrongly. Choose another sound track under Audio, and make them again.

? The lines come a little late.
Lines begin when a word is heard. If they’re all off by the same bit, choose [[Sync to the Speech]] in the same panel.

? How do I make them for another language than my Mac’s?
For now it’s the first language in [[System Settings › General › Language & Region]].
