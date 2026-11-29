## About me

I am a software developer and at the time of writing (2026) I have 7+ years of professional experience as a software developer. I have been active in the open source world for most of that time and always had fun creating hobby projects. My main experience lies in fullstack development but also a lot in mobile development and web technologies in general.
My experience with AI (before this project started) was very limited. Of course, I followed the developments around me and I had sent some prompts to ChatGPT, but I had not really "used" it. But since everyone seemed to shout that it would take over software development, I felt it was time to try.


## Prelude

My goal with this project was twofold: 
- I wanted to create a platform that combines daily planning with activity recording for my own usage. I have not seen any projects that combine both approaches, especially combined with todo lists and think that it is a very useful combination - at least for me personally.
- My second goal is about my knowledge about AI: I started to conceive this idea exactly when "Vibe Coding®" was becoming a thing and when AI models started to become actually useful for programing.

But I also wanted to catalog my experience and not just "use" AI. In order to make it wort while, I wanted to experiment and not just create but also waste some time to learn from the experience. Mostly for myself, but maybe also for others to draw from my experiences. This is what this page is all about. I have logged every prompt that I have used and linked the untouched result as their own commit. And often I added my thoughts to it. Looking back at it, it might be a little too much information to be useful - especially since AI is already at a very different place than when I started. But I am publishing it anyway. I expect this to stay quite unnoticed since there are smarter people out there who have shared their knowledge about AI already. But if you have questions, inputs or just want to have a conversation, please free to open a thread in the discussion form.


## The setup

I went into this project with two main questions (regarding AI):
- How different is my experience with a new technology vs something I already know?
- How many instructions do I actually need to give? Will it choose a good implementation without guidance?

I chose the stack for this project based on these questions. I wanted it to contain enough new technologies to track my learnings but also wanted to have enough control to be able to tell how well AI was doing. In general my approach was: Be careful with the backend: you don't want to create unprotected servers. Be more lenient with the frontend: Worst case, people don't use because it does not work.

### Backend:
- **TypeScript and Node.js**: I have vast experience with both, which is why I chose them. The backend is the most critical in terms of security and performance. So I wanted to be able to tell right away if AI starts to implement something ify (and spoiler alert: I am very happy I did)
- **Nest.js**: I wanted to have at least one element that I am new to in the backend. Otherwise, I could have just copied and pasted the code from other projects. So I chose Nest.js, because I had not used it before. However, I have used many other backend frameworks before, so I would be able to tell if there are structural problems.
- **Database**: Sqlite with better-sqlite and Kysely: A standard choice for self-hosted open source projects with which I had a lot of experience with.
- **SqlMorpheus**: This was an exciting choice for me: It's a library that I had written myself and only published a few months prior. So AI knew less about it than me.

### Frontend:
- **Dart / Flutter**: This was completely new territory for me. So I would mainly have to trust AIs implementation and figure out its mistakes as I go. But since it is only used in the client, AI would not be able to do much damage.
- **SQLite with Drift**: This was mainly chosen because it would let me use the same database logic on every platform


## The plan

I started with a "cheaper" model. My main goal was to see with how little tokens I could get away with. But also learn about common AI mistakes before I would move to a more powerful model.
So I started with AI Gemini Flash, which my IDE recommended as a strong allrounder that is inexpensive in token usage.
I later switched to Claude Opus 5.5 which - at the time - was praised as one of the best models for software development.


## The start

I manually created a project consisting of a hello world backend using Nest.js and a todo template app using Drift in Flutter (https://github.com/simolus3/drift/tree/develop/examples/app). I did not use a Hello world setup for Flutter because I wanted AI to adhere to the Drift template.

## The detailed log
- I started out using Gemini Flash 3.6 & 3.7. All the prompts and responses are [here](./1_gemini_flash_lite.md)
- I later switched to Claude Opus 5.5 . All the prompts and responses are [here](./2_claude_opus.md)

## The aftermath

At some point I stopped logging my prompts and officially "ended the experiment". I felt that I had done sufficient experiments and that my logs did not add any new information. Also, making sure the AI changes remain in their own commit and that I save all my conversations, was quite time-consuming. So I was looking forward to use my new skills and actually save some time instead of focussing on finding "gotchas" in the code that I can mention in my log.

## Looking back

### What have I learned from this project?
My takeaway is a very mixed bag of feelings. On the one hand, there is no denying that it saves a lot of time when used correctly. On the other hand, it is hard to tell how much time is saved and how "real" the saving in time actually is: I usually ended up with exactly what I asked for, which created the feeling of huge progress in a matter of minutes. But there were plenty of times, where I realised quickly that I had to do major course corrections - especially when performance and scalability was involved. The time I spent understanding the new code and changing it, combined with the time writing the prompt, probably took longer than without AI. Especially since I often found side effects of its initial choices way later. But the initial feeling of how fast it finished the task, still remained. Turning the feeling into a bias. So I cannot safely tell how much time AI actually saved me.

But there are things, where I cannot argue with its usefulness. Especially when I am not familiar with the technology or the language. On the other hand, I found that the less detailed instructions I gave it, the more problematic code was created.
However, fuzzy instructions like "make it pretty" worked surprisingly well for UI work and definitely saved me a lot of time.(Granted, UI is not my strong suit, so I usually struggle a long time until I create something pretty).


### How different is my experience with a new technology vs something I already know?

In my experiment, these two concepts were split into backend and frontend: The backend technologies I knew quite well, so my role was mainly to make sure AI does a good job. For the frontend, I had zero starting experience with Dart / Flutter, so my role was to learn from what AI teaches me.

#### The backend

I think this boils down to the fact that AI is less reliable in the backend just because the stakes are higher. When I asked it to do tedious mundane tasks (e.g., adding endpoints and logic to an already established controller structure), I was thankful for the help and time saved. But when having to come up with a new code design structure, it was quite frustrating: In the old days, when the implementation is complex with lots of side effects, I would design a plan and when it feels thought out, I would start implementing. During implementation, I would usually stumble over scenarios I had not taken into account. This would often lead me back to the drawing bord multiple times. But on the way, I would still create something functional, giving me the endorphins to keep me motivated. With AI, I have the same problems, but I am not the one creating it and my role turns into someone who has to nag AI to do it properly. If done right, I still save a lot of time (if done wrong, it doesn't and I spend a lot of tokens for nothing), but it is a lot less rewarding.

The only new(ish) technology in the backend was Nest.js. And I would say, it did an OK job. There were some odd choices I realised later on. But the backend is quite simple, so there is not much to mess up.
For SqlMorpheus the situation was reversed: I have created that migration library, and it is not well known, so there is virtually no example code apart from the one in the repository AI can learn from (it did however have a detailed documentation which should have been sufficient - especially since it does not require much code to set up and use).
Google Gemini Flash did not understand its purpose (that migration is done automatically). Its first attempt completely missed its purpose and I would to regularly have to remove migration code that was completely pointless. Claude Opus was a bit better but still misunderstand SqlMorpheus several times. I cannot say Opus was better because time had passed (and it had time to "learn" the library) or because the model was just better than Gemini Flash.

#### The frontend

The start was frustrating. There were a lot of things that felt "off" and since I did not know the language it took me a while to come up with a better solution. Starting without AI is not that different, but again, I was not the one creating, so my dopamin reward was quite limited. On the other hand, I had a live tutorial on my project and I learned more (and possibly faster?) than I expected. The only caveat is the fact that I cannot entirely trust if the tutorial taught me good thing.
I also ended up with a code base for the client that I might have structured differently if I had known more from the beginning. One example is its over reliance on providers. I understand, that Riverpod can save a lot of code and time. But it does have a tendency of adding dependencies that are hard to grasp making the code difficult to read and follow.

### Where did it mess up the most?
- I would never use AI without any way of monitoring its changes. Sometimes, Gemini Flash or Opus would just silently change things that were fully distinct to its task. It did not happen too often and most of the time I could see why the change happened. But almost every time it was not a desired change Sometimes because that code was supposed to be changed later or because the AIs was just opinionated for no reason.
- AI's initial code structure was quite chaotic, and it would ignore the existing structure multiple times. But that got better over time. I am assuming because the project had more content making the structure more clear. I would not trust AI to create a completely fresh project and deciding its code structure. I also might not have had that issue if I had started with a stronger model from the start.
- Whenever it had to deal with lists of data, scalability was completely ignored. A lot of times, it would just load all rows from the database and just cache everything, ignoring that this would lead to problems in the long run. It would also map long lists back and forth into different structures instead of caching them or preparing them in the correct structure from the start. I felt that issue even stronger with Opus than with Gemini Flash.
- The default of Opus and Gemini Flash seemed to be, to install older major versions of libraries when they have breaking changes. I do not understand why.
- My experience of just asking AI (Opus) to improve its own code, ended up in the most overengineered code I have ever seen (see [the CalDAV implementation](./2_claude_opus.md#caldav-endpoint)).

### How do I use AI now?
- I have found it to be useful in many ways. Especially when I have to "fill a blank paper" I find it very useful to have something to go off on. However, that only works when I can be very specific in my prompt. In areas where I don't have all the knowledge / information when I am starting, I often have AI have a go, read through its implementation, remove its changes and have it do it again based on a better prompt.
- I am not the best at UI development, and it usually takes a lot of rounds of trial and error until something looks good. Using AI speeds up my development time immensely. I also find that in UI, I need to worry less about the impact of poor code choices by AI.
- The moment business logic starts to get involved, I pay a lot more attention to its choices. Especially when the code has to handle big datasets or performance is more important. That is when I find myself correcting AI the most.
- When venturing into a new area (a new framework or unknown standard) it is very useful to get a blueprint for the implementation. As said above, I usually don't use the first implementation but base my following prompts on what I learned from its implementation.
- The area I now use AI the most is writing tests. It is very good at finding edge cases and I find creating tests quite tedious.

During this experiment, I added the following to my AGENTS.md:
```
- Reuse and / or generalize code wherever possible.
- Always prefer existing libraries over implementing solutions yourself unless otherwise instructed.
- Always prefer the newest version of a library over an older version unless otherwise instructed.
- If you have to diverge from instructions or are unsure, always ask before continuing.
```
(The last addition seems to do very little. I think the reason being that current agents do not seem to have a routine for AI to pause and ask for clarification **during** implementation - which is when the most diversions turn up / occur)