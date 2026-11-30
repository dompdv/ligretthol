# Ligretthol

This is a hobby project. It is a digital implementation of the **Ligretto** card game, built as a real-time multiplayer web application using **Elixir/Phoenix LiveView**. It was a fun project: leveraging Elixir multi-process abilities, not using any database, not writing a line of javascript (thanks Liveview).

## What is Ligretto?

**Ligretto** is a fast-paced card game where 2-4 players try to get rid of their "ligretto" pile (a stack of 10 cards) as quickly as possible by playing cards on shared central stacks. See [Ligretto](https://en.wikipedia.org/wiki/Ligretto)

![Home](./C1.png)
![Waiting room](./C2.png)
![Game](./C3.png)

### Game Mechanics:
- Each player has 40 colored cards (red, blue, green, yellow) numbered 1-10
- Players have 4 card areas:
  - **Ligretto pile**: 10 cards face down (goal is to empty this)
  - **Hand deck**: remaining cards face down  
  - **Displayed cards**: up to 3 cards flipped from hand deck
  - **Series slots**: 3-5 individual card slots (depends on player count)
- **Shared stacks**: Central area where all players play cards (16 stacks total)
- **Winning**: First to empty ligretto pile wins the round, score based on cards played vs cards remaining


## Current Status

The project is **fully functional and playable**! 🎉

### ✅ Complete Features:
- **Complete game interface** with interactive cards
- **Mouse and keyboard controls** for playing cards
- **Multiplayer lobby** with invitation links
- **Complete round management** with scores and history
- **Real-time display** of other players' actions
- **Blocking system** and automatic card shuffling
- **Responsive interface** adapted to different screen sizes

### 🎮 How to Play:

#### 1. Creating and Joining a Game:

**For the host:**
1. Go to the game URL
2. Click "Create new game"
3. Enter your username
4. Click the "Invitation link" button to copy the URL
5. Share this link with your friends (2-3 other players)
6. Wait for all players to join
7. Click "Start game" when everyone is ready

**To join a game:**
1. Click on the invitation link you received
2. Enter your username (must be unique)
3. Wait for the host to start the game

#### 2. Game Controls:

**Keyboard Controls (recommended for speed):**
- `A, Z, E, R, T`: Play from series slots 1-5
- `I`: Play from Ligretto pile
- `O`: Play displayed card
- `P`: Turn over 3 cards (show_three)

**Mouse Controls:**
Click directly on playable cards

## Technologies Used

- **Elixir/Phoenix LiveView**: Real-time backend
- **TailwindCSS**: Responsive user interface
- **Phoenix PubSub**: Multiplayer synchronization
- **OTP GenServers**: Game state management
