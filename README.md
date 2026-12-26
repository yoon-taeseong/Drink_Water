# Drink Water

English | [한국어](README.ko.md)

A macOS app that weighs your cup on the MacBook trackpad and keeps track of how much water you drink each day.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/home-en-mono.png">
  <img src="docs/home-en.png" alt="The app window. A fish tank drawn in dots shows 1,260ml for today, with a goldfish swimming in it. Below are the cups, today's records, and a calendar.">
</picture>

Register your empty cup once. After that, put the cup on the trackpad each time you refill it, and the app adds `measured weight - cup weight` to today's total. If you set a daily goal, the tank fills up as you drink.

You don't have to open the app window. Click the cup icon in the menu bar to see today's water and weigh your cup right there. When you reach your goal, a goldfish appears in the icon.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/popover-en-mono.png">
  <img src="docs/popover-en.png" alt="Two menu bar windows. On the left, 1,260ml so far with 740ml to go. On the right, the goal is reached at 2,040ml and the cup icon in the menu bar has a goldfish in it.">
</picture>

## What you need

- An Apple silicon MacBook with a Force Touch trackpad (only tested on a 13-inch MacBook Air M4)
- macOS 14 or later
- A cup that isn't metal and weighs more than 30g, such as a glass

## Install

1. Download the `.dmg` file from [Releases](https://github.com/yoon-taeseong/Drink_Water/releases) and open it.
2. Drag "Drinking Water" to the "Applications" folder and open it from there.
3. The app isn't notarized by Apple, so macOS blocks it the first time. Go to System Settings > Privacy & Security and click "Open Anyway".

You can also build it yourself. You need Swift 6 or later, which comes with Xcode.

```bash
git clone https://github.com/yoon-taeseong/Drink_Water.git
cd Drink_Water
scripts/build-app.sh
open "dist/Drinking Water.app"
```

## How to use it

The app walks you through these steps the first time. If you quit halfway, it picks up where you left off.

1. Press Space. The first time, you weigh your **empty cup**. After that, weigh the cup with water in it each time you refill it.
2. Clear the trackpad and rest one finger on it lightly.
3. When you hear a sound, keep that finger where it is, put the cup on the trackpad, and let go of the cup.
4. When you hear another sound, take the cup and your finger away. Check the result and press Enter to save it. Space weighs again, and Esc cancels.

The weight of the cup can press the trackpad and click. While weighing, keep the pointer over the app window, or over the menu bar window if you started there. Wipe the bottom of the cup first so that no water gets on your MacBook.

### More than one cup

- Click "Add cup" to register another cup. The cup with the light on is the selected one, and Space weighs with that cup.
- Press 1 to 9 to select the cup with that number and start weighing right away.
- Double-click or right-click a cup to change its name, color, or icon.
- Delete a cup with "Delete" at the bottom left of its info window, or from the right-click menu. Your water records stay.

### Daily goal

- Click "Set goal" to set one. The app also works without a goal.
- A goal can be from 100ml to 9,900ml. It applies from the day you set it, and past days keep the goal they had.
- When you reach your goal, the water rises above the number and there are three fish.

### Past days

- Click the small calendar to open the large one. Pick a date to see that day's tank and records.
- If you weigh water while looking at a past day, it is still saved to today.

### Menu bar

- The cup icon in the menu bar fills up as you get closer to your goal. When you reach it, a goldfish appears in the cup.
- Click the icon to see today's records. You can also pick a cup there and weigh it with Space or a number key.
- While weighing, the window stays open even if you click outside it. If the keys don't respond, click the window once.
- Closing the app window leaves the app running in the menu bar. To quit, press ⌘Q or click "Quit".

### Language

- The app follows your Mac's language. It is in Korean on a Mac set to Korean, and in English everywhere else.
- To change only this app, go to System Settings > General > Language & Region > Applications, add "Drinking Water", and choose a language.

### Dark Mode

- When your Mac is in Dark Mode, the app turns black and white. The background stays light gray. Cup colors look gray too, but the colors you picked are kept.

![The app window in black and white](docs/home-en-mono.png)

## Where your data is stored

Your cups, records, and goals are stored only on your Mac and are never sent anywhere. They stay even if you rebuild or delete the app. Quit the app before you run the commands below.

Back up:

```bash
defaults export io.github.yoon-taeseong.DrinkingWater ~/Desktop/drinking-water.plist
```

Restore from a backup (this replaces your current records with the ones in the file):

```bash
defaults import io.github.yoon-taeseong.DrinkingWater ~/Desktop/drinking-water.plist
```

Delete everything (this can't be undone):

```bash
defaults delete io.github.yoon-taeseong.DrinkingWater
```

## Accuracy and limits

- The app assumes you drink everything you pour. If you top up a cup that still has water in it, the leftover water is counted twice.
- Metal cups, such as stainless steel ones, sometimes read much lighter than they are, so they aren't recommended.
- Amounts are in milliliters only.
- You can't delete a saved record or weigh a registered cup again yet. If a cup was weighed wrong, delete it and add it again.
- The app uses a private Apple framework, so it may stop working after a macOS update.

## Credits and license

This project is under the [MIT License](LICENSE). It was made possible by these projects:

- [TrackWeight](https://github.com/KrishKrosh/TrackWeight) by Krish Shah: the idea of weighing things on a trackpad, and the way to measure
- [OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) by Takuto Nakamura: the library that reads trackpad pressure. This app uses [Krish Shah's fork](https://github.com/KrishKrosh/OpenMultitouchSupport).

The full license texts of both projects are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
