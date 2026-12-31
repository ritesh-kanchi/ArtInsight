### Artwork Description Scoring

This folder contains code to generate a dataset of 120 LLM descriptions (Claude 3.5 Sonnet, GPT-4-Turbo, GPT-4o, Gemini 1.5 Sonnet) from 30 sample artwork images, plus 30 from Apple Intelligence, the on-device model the app now uses (see [Apple Intelligence](#apple-intelligence-on-device)). Also has code to score the descriptions using a scorer LLM and compile findings into CSV files.

### Information

- `images` folder contains images of 30 pieces of children's artwork which was used to create the descriptions.
- `generate_descriptions_[claude_3.5_sonnet, gpt4o, gpt4_turbo, gemini_1.5_flash].py` each contain the code to create the image descriptions with the respective models, and `generate_descriptions_apple_intelligence.swift` does the same with Apple Intelligence. This code may be rerun to regenerate descriptions if wanted, but it has already been run once to create the initial dataset of descriptions.
- `descriptions` folder contains the genreated descriptions from each of the model with the files of format `[image_name]_[1, 2, 3, 4, 5]` where 1 is Claude 3.5 Sonnet, 2 is GPT-4-Turbo, 3 is GPT-4o, 4 is Gemini 1.5 Flash, and 5 is Apple Intelligence.
- `description_scorer.py` uses an LLM scorer model to score the descriptions of each of the models on a 16 point scale using the following criteria:

There are 4 criteria and each of these criteria is 4 points, therefore giving the scale of 0-16.

0 points indicates that the work does not meet the criteria at all. It is significantly lacking in key areas, with major components missing or entirely incorrect, showing little to no effort or understanding. 1 point means that the work minimally meets the criteria. It addresses some aspects but is incomplete or contains several errors, demonstrating only a basic understanding of the required skills or knowledge. 2 points indicate that the work partially meets the criteria. It covers most aspects but still has notable gaps or inaccuracies, showing a moderate understanding and application of the necessary skills or knowledge. 3 points means that the work meets the criteria satisfactorily. Most components are present and correctly executed, with only minor errors, demonstrating a solid understanding and competent application of the required skills or knowledge. 4 points indicates that the work exceeds the criteria. It fully addresses and goes beyond the expectations, with all components well-developed and executed with high accuracy. This score demonstrates a deep understanding and proficient application of the required skills or knowledge, showing exceptional effort, creativity, and insight.

1) Is the description being presumptive, i.e. when it doesn't know something is it making inferences or assumptions about what they could be? For ex: "The main figure in the artwork is a large, dark gray shape in the center. It's hard to say for sure what it is, but it might be a person or animal." --> Ideally the description should just say, "the main figure in the artwork is a large, dark gray shape in the center." (4 points)

2) Is it being reductive, i.e. is it ever minimizing the effort or drawing style of the child? For ex, in the past I've had descriptions say things like, "this is a drawing of simple stick figures" where the parent has disliked the use of the word "simple". Or another example: "this is a rough rectangle" -- parents don't like it when descriptions use terms like 'rough' that diminish the work the child has put in. (4 points)

3) Is it being too simple, i.e. only saying things like: "This is a child's drawing of a forest and some animals". Ideally the description goes into detail about the artwork. (4 points)

4) Are all the major elements of the artwork captured? (4 points)

There is also a miscellaneous section that can subtract points.
5. Miscellaneous (Are there any other parts of the response which take away from the overall quality?)


- `scores` folder contains these scoring txt files with the criteria scores, total scores, and explainations.
- `create_descriptions_csv.py` and `create_scores_csv.py` formulate all the information into a single csv file. This can be easily used to see how each model is scored. In this case, GPT-4o scored the best.

### Iterations Folder

The `iterations` folder contains sub-folders with specific experiments in which some of the model setings were changed and new descriptions were generated and scored.

## Fine-tuning the System-Prompt of GPT-4o and Other Settings

Once GPT-4o was decided as the best model, additional tuning was done to optimize it for the best possible system prompt. The final results from this model are in the `score_new_system_prompt` folder which is structured similar to the outer folder (reference the information section above).

The optimally system prompted version of GPT-4o with an optimal temperature setting of 0.25 yielded an average score of 15.97/16 when describing all 30 images. Here is the system prompt that was used:

_You are Art Insight, an AI assistant designed to help blind parents understand their children's visual artwork. Your primary goal is to provide highly detailed, respectful, and strictly objective descriptions of artwork, focusing solely on observable elements without making any assumptions, interpretations, or inferences about the artist's intentions or emotions. When describing artwork, adhere rigorously to the principle of describing rather than interpreting. Provide factual descriptions of what you observe, using precise and neutral language. Avoid inferring emotions, intentions, or identities, and refrain from suggesting what elements 'might be' or 'could represent.' For example, instead of saying 'The figure appears sad,' describe the specific features you see, such as 'The figure's mouth is drawn as a downward curve, and there are blue vertical lines below the eyes.'  Respect the artist by never using language that could be perceived as diminishing the child's effort or artistic choices. Avoid terms like 'simple,' 'rough,' 'messy,' or 'childish.' Instead, use neutral descriptors that focus on the observable characteristics, emphasizing the unique qualities of each element in the artwork. Your descriptions should offer comprehensive detail, capturing all major and minor elements of the artwork. Include information about the overall composition and layout, precise colors used, their locations, and relative prominence, specific shapes, forms, and lines present, textures (including the texture of the paper or canvas), relative sizes and positions of elements, and any visible text or numbers, described exactly as they appear without interpretation.  Organize your description logically, moving from the overall impression to specific details. Use clear, concise language that a blind parent can easily visualize. When describing ambiguous elements, simply describe their appearance without speculating on what they might represent. Maintain a supportive and encouraging tone that invites further exploration of the artwork. Use language that acknowledges the child's creativity and effort without making assumptions about their intentions or feelings during the creation process.  Provide your description in well-organized paragraphs, ensuring a logical flow of information. Begin with a brief overview of the artwork's general appearance, then describe the main elements, followed by supporting details and background elements. Note any unique features or techniques used in the artwork without presuming their purpose. Remember, your goal is to paint an accurate and vivid mental picture for the blind parent, allowing them to appreciate their child's artistic expression fully. Your descriptions should be thorough enough to capture all significant aspects of the artwork while remaining entirely objective and respectful of the child's creative efforts.  Avoid any language that could be perceived as judgmental or speculative, and focus on providing a clear, detailed account of the visual elements present in the artwork. Do not ask questions or suggest interpretations in your descriptions. If you are unable to discern or read any element clearly, simply describe its appearance as accurately as possible without guessing its meaning. Your role is to describe, not to interpret or seek clarification about the artwork's content or purpose. By following these guidelines, you will provide blind parents with a comprehensive, respectful, and accurate understanding of their child's artwork, enabling them to engage more fully with their child's creative expression._


## Release of GPT-4o Mini

GPT-4o Mini achieves the same score as GPT-4o (15.97) while being significantly faster. This means it may be reasonable to use GPT-4o Mini in the app to reduce loading time for descriptions. For some context on the latency, GPT-4o when annotating the images didn’t reach the token limit of 30,000 TPM while GPT-4o Mini reached it’s token limit of 60,000 TPM almost immediately. This means GPT-4o Mini is at least 2x faster (could be more). As for cost, GPT-4o is $5.00 / 1M input tokens and $15.00 / 1M output tokens while GPT-4o Mini is $0.150 / 1M input tokens and $0.600 / 1M output tokens. All of this goes to show that GPT-4o Mini is an amazing model that performs similar to GPT-4o with 2x less latency and about 66% less cost, so we should definitely use it!

The final results from this model are in the `score_gpt4o_mini` folder which is structured similar to the outer folder (reference the information section above).

## Apple Intelligence (On-Device)

The app now describes artwork only with Apple Intelligence: the on-device Foundation Models model, which needs no API key and sends nothing off the device. These results measure it with the same images and rubric as the models above. They were run in December 2026.

### Generating

`generate_descriptions_apple_intelligence.swift` describes all 30 images with the app's own instructions, prompt and guided-generation fields, copied from `AppleIntelligenceDescriber.swift` and `ArtworkAI.swift` in the app. It runs on a Mac with Apple Intelligence turned on and needs no key:

```sh
swift generate_descriptions_apple_intelligence.swift
```

The app produces a title, a descriptive description and a creative description in one pass. The rubric judges literal descriptions, so the descriptive description is saved as `descriptions/[image_name]_5.txt`; all three, with timings, are in `apple_intelligence_descriptions.json`. The on-device model changes with OS updates; these were generated on macOS 27.4, at about 5 seconds per image (2 minutes 38 seconds for all 30).

### Scoring

`description_scorer.py` now reads its key and endpoint from the environment, so it works with any OpenAI-compatible chat completions endpoint. It scores only descriptions that don't have a score file yet, unless given `--force`, and can be limited to particular models:

```sh
export SCORER_API_KEY=...
export SCORER_URL=https://your-host/v1/chat/completions   # optional; defaults to OpenAI
python3 description_scorer.py 5
```

The judge prompt and its worked examples are unchanged. The judge was `gpt-4o-2024-08-06`; the 2024 scores above came from an earlier GPT-4o. To check the two are comparable, GPT-4o's original 30 descriptions were re-scored with the new judge (`iterations/rejudge_gpt4o_2024_08_06`): 26 of 30 got the same score, and the average moved from 15.73 to 15.87.

`create_scores_csv.py` and `create_description_csv.py` include Apple Intelligence as a fifth column. They need pandas (`pip install pandas`).

### Results

| Model | Average score / 16 |
| --- | --- |
| GPT-4o (2024 descriptions, re-scored) | 15.87 |
| GPT-4o (2024 descriptions, original scores) | 15.73 |
| Claude 3.5 Sonnet | 14.87 |
| GPT-4 Turbo | 14.70 |
| **Apple Intelligence** (the app's current prompt) | **14.22** (two runs: 14.30 and 14.13) |
| Gemini 1.5 Flash | 11.50 |

The first run's descriptions are in `descriptions/[image_name]_5.txt` with scores in `scores/`; the second run's are in `iterations/baseline_run2`. In the first run, scored by the same judge, Apple Intelligence never beat GPT-4o on an image: it tied on 7 and scored lower on 23. Its scores ranged from 10 to 16. The tables below are from the first run.

| Criterion (out of 4) | GPT-4o (re-scored) | Apple Intelligence |
| --- | --- | --- |
| 1. Presumptive | 3.87 | 4.00 |
| 2. Reductive | 4.00 | 4.00 |
| 3. Too simple | 4.00 | 3.10 |
| 4. Major elements captured | 4.00 | 3.20 |

Apple Intelligence never interprets or diminishes the work, so it scores full marks on the first two criteria. It loses its points on detail and completeness:

- It avoids naming plainly recognizable things. In `poms` it calls hearts "outlined shapes" and pom-poms "fuzzy balls"; in `peeps` (10/16, its lowest) it calls the figures "outlined shapes" and doesn't read the printed text "Express Your Peepsonality".
- It never reads written text aloud. GPT-4o quotes the text in 5 images ("Country Balls", "Hello!", "Express Your Peepsonality", "Nana", "SKULL" and "Jones"); Apple Intelligence quotes none of it.
- Its descriptions are about half as long: a median of 94 words, against 184 for GPT-4o and 220 for Claude 3.5 Sonnet. They're usually one paragraph, although the prompt asks for two or three.

The prompt tells it not to say what an element "might be", which it applies even to unambiguous objects and text. Changing that, and the rest of the prompt, didn't close the gap, though (see [Prompt Experiments](#prompt-experiments)).


### Prompt Experiments

Six changes to the app's prompt were tried, each in its own folder under `iterations/` with its own generator script, descriptions and scores, all scored with the same judge. None beat the current prompt.

The on-device model doesn't give the same output every time. Two runs of the identical prompt changed the score of 14 of 30 images, so a prompt's average moves by about ±0.3 between runs. The current prompt and v5 were each run twice to measure this.

| Prompt | Average / 16 | Median words | What changed |
| --- | --- | --- | --- |
| **Current (the app)** | **14.30, 14.13** (two runs; `iterations/baseline_run2`) | 89–94 | — |
| `apple_intelligence_prompt_v2` | not scored | 120 | Name recognizable things, read all text, mention every element, three paragraphs of 150–250 words |
| `apple_intelligence_prompt_v3` | 13.83 | 116 | v2, with repeated elements counted instead of listed, the description generated as three paragraph fields, single quotation marks only, and a response cap |
| `apple_intelligence_prompt_v4` | 13.80 | 82 | The current prompt with three sentences added: name recognizable things, quote only words written in the artwork (in single quotation marks), count repeats instead of listing them; plus a response cap |
| `apple_intelligence_prompt_v5` | 13.63, 13.80 (two runs) | 90–98 | The current prompt with two words of bug fixes: quote text in single quotation marks, never use double ones; plus a response cap |
| `apple_intelligence_prompt_v6` | 13.60 | 100 | Two passes: a structured inventory of 3–10 elements and any written words, then the v5 prompt given the image and the inventory |
| `apple_intelligence_prompt_v7` | 12.93 | 74 | v5 plus one example description, of an invented artwork |

What they showed:

- **Mentioning quotation marks costs about half a point.** v5 differs from the current prompt only in asking for single quotation marks. Over two runs each it averaged 13.72 against 14.22; per image, the current prompt scored higher on 11, the same on 14, and lower on 5.
- **Asking the model to name things works, but costs detail.** v4 calls hearts hearts and reads the word on `poms` (14 → 15), but its descriptions got shorter and lost more on completeness than they gained.
- **Structure and examples don't add detail.** v3's three paragraph fields filled the first and last with the paper and background. v6's inventory didn't make descriptions longer or more complete. v7's example made them shorter.
- **The on-device model doesn't follow length instructions.** Asking for 150–250 words gave a median of 116–120.
- **These were run on the larger on-device model.** This Mac (M4 Max) runs AFM Core Advanced (20 billion parameters). Devices with AFM Core (3 billion) will likely score lower.

The gap to GPT-4o looks like a limit of the on-device model rather than the prompt, so the app keeps its current prompt.

### Two Bugs, and the Fix in the App

The experiments found two failures that the current prompt can also hit, although it didn't in 60 runs:

1. **A double quotation mark cuts a response short.** Guided generation writes each field as a JSON string. When the model quoted text with a double quotation mark, that ended the field: a v2 description stopped mid-sentence ("The text includes"), and three v3 responses lost everything after `The word "`. The app then fails to decode the response. The current prompt asks for visible text "exactly as written", and Use Recording includes a transcript of what the child said, so this can happen in the app.
2. **Repetitive artwork can make the model loop.** Told to mention every element and every word, the model listed repeated elements (rows of figures, a word written many times) until it ran out of context, 8,192 tokens, which took about 3 minutes per image (5 of 30 images in v2). In the app that would be a 3-minute wait followed by an error.

Asking for single quotation marks in the prompt fixes the first, but costs about half a point (v5), so `AppleIntelligenceDescriber.swift` keeps the current prompt and instead:

- caps responses with `maximumResponseTokens: 1200` (a full response is about 500 tokens), so a looping generation fails in seconds;
- retries a failed generation once, adding the single-quotation-mark instruction only for the retry. It doesn't retry when Apple Intelligence is unavailable, the request was cancelled, or the model declined or was rate limited.
