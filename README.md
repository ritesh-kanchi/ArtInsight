<img alt="The ArtInsight app icon: a camera with a flower lens and yellow sparkles." src=".github/readme/cover.png">

# ArtInsight

ArtInsight is an iOS app that helps parents who are blind or have low vision (BLV) engage with their sighted children's artwork. Take a photo of a drawing or painting with the accessible camera, and ArtInsight writes a title and two descriptions of it, on device with Apple Intelligence or with a model you choose: a _descriptive_ one that sticks to what is on the page, and a _creative_ one that offers interpretations. Following findings from formative research, children and parents can edit the descriptions, or refine them with a voice recording, and every artwork is saved in the app's Library for later.

> [!NOTE]  
> This fork of [makeabilitylab/ArtInsight](https://github.com/makeabilitylab/ArtInsight) rebuilds the app for iOS 27 and Liquid Glass, and makes it work entirely on device by default.

## What's New

**Private, on-device descriptions**

- Artwork is described with Apple Intelligence through the Foundation Models framework, with guided generation returning the title and both descriptions in one pass. By default nothing leaves the phone, and no accounts or API keys are needed.
- OpenAI, Firebase Analytics and logging are removed. A privacy manifest declares no tracking and no collected data.
- On the project's artwork-description rubric, these descriptions score 14.2 out of 16, against 15.9 for GPT-4o, the model the app used before; see [Artwork-Description-Scoring](Artwork-Description-Scoring/README.md#apple-intelligence-on-device).
- When Apple Intelligence isn't available, the app says why (device not eligible, turned off, model still downloading) and offers to save the photo so it isn't lost.

**Bring your own model**

- People who'd rather not use Apple Intelligence, or whose device doesn't support it, can choose _Your Own Model_ in Settings and enter a server address, a model name and an optional API key. Any service with an OpenAI-compatible Chat Completions API works, including local servers, as long as the model accepts images.
- The server plugs into the same Foundation Models session through a custom `LanguageModel`, so it gets the same instructions and returns the same structured title and descriptions; only the model changes.
- The API key is kept in the Keychain on the device. Settings states that pictures, and transcripts of recordings, are sent to the chosen server, and the app says when the server rejects the request or can't be reached.

**iOS 27 and Liquid Glass**

- A full-screen camera modeled on the iOS 27 Camera app, with floating glass controls and a marked 3:4 frame that matches the saved photo.
- Zoom stops come from the phone's own lenses (ultra wide, 1x, 2x and each telephoto), with pinch to zoom and a single adjustable Zoom control for VoiceOver.
- A layered Liquid Glass app icon in light, dark and tinted appearances, and a matching `camera.macro.sparkles` custom SF Symbol.

**Library and artwork**

- Search matches titles, artists, descriptions and the month and year taken; an artist filter appears once there is more than one artist.
- The Library opens with a zoom transition from the camera's thumbnail (a crossfade with Reduce Motion).
- The artwork screen uses the system navigation bar, with an Options menu for Save to Photos, Regenerate Content and a destructive Delete Artwork.

**Voice recordings**

- A Recording tab in the style of Voice Memos: a large record button, a 3-2-1 countdown, elapsed time, and a compact player with a scrubber.
- _Use Recording_ turns the transcript into a refined description. Microphone and speech recognition are asked for only on the first recording, and recordings still save if speech recognition is denied.

**Photos**

- Import artwork from Photos, Save to Photos with add-only access, and an optional setting to save every capture to Photos as it is taken.

**Siri, Shortcuts, Spotlight and Control Center**

- App Shortcuts to capture, describe, read aloud and open artwork, or open the Library. _Describe Artwork_ takes any image and speaks its title and description.
- Saved artworks are indexed in Spotlight, and a Capture Artwork control opens the camera from Control Center, the Lock Screen or the Action button.

**iPhone Duo**

- Layouts size themselves from the space offered rather than the screen, so they work on both displays; controls move to the outer display's system rail, and artwork stays clear of an active fold.

**Accessibility**

- VoiceOver labels, hints, announcements and focus moves throughout; the camera and recording screens pass Xcode's accessibility audits, with Increase Contrast and Reduce Motion variants.

**Under the hood**

- Each artwork is stored as `artwork.json` plus `image.jpg`, written atomically off the main thread. Artworks saved by earlier versions migrate automatically on first load.
- A Settings screen covers library layout, the description model (Apple Intelligence status, or your own model's server), exporting descriptions, permissions and the app version.
- Unit tests cover storage migration and the zoom maths; UI tests cover the recording flow and accessibility audits.

## Research

Cite the ArtInsight IUI 2025 paper:

Arnavi Chheda-Kothary, Ritesh Kanchi, Chris Sanders, Kevin Xiao, Aditya Sengupta, Melanie Kneitmix, Jacob O. Wobbrock, and Jon E. Froehlich. 2025. ArtInsight: Enabling AI-Powered Artwork Engagement for Mixed Visual-Ability Families. In 30th International Conference on Intelligent User Interfaces (IUI ’25), March 24–27, 2025, Cagliari, Italy. ACM, New York, NY, USA, 21 pages. https://doi.org/10.1145/3708359.3712082

This work was supported in part by the National Science Foundation grant 2125087. This work was also supported in part by The Mani Charitable Foundation. Any opinions, findings, conclusions or recommendations expressed in our work are those of the authors and do not necessarily reflect those of any supporter.

This work has been conducted through the [Makeability Lab](https://makeabilitylab.cs.washington.edu/) and the [ACE Lab](https://depts.washington.edu/acelab/) at the University of Washington.

## Developer Guide

This project consists of two key pieces: the ArtInsight iOS application, and the artwork scoring scripts to test various models with some example children's artwork (found in the Artwork-Description-Scoring folder). All names and personal identifiers have been scrubbed from the artwork and the subsequent descriptions, and these images were provided to the researchers to use with consent from the parents of the child artists.

| Folder                                               | Contents                                           |
| ---------------------------------------------------- | -------------------------------------------------- |
| `Mixed-Ability-Artwork/Mixed-Ability-Artwork`        | The iOS app (SwiftUI), including its App Intents   |
| `Mixed-Ability-Artwork/ArtInsightControls`           | The Capture Artwork control for Control Center     |
| `Mixed-Ability-Artwork/Mixed-Ability-ArtworkTests`   | Unit tests (storage migration, capture zoom)       |
| `Mixed-Ability-Artwork/Mixed-Ability-ArtworkUITests` | UI tests and accessibility audits                  |
| `Artwork-Description-Scoring`                        | Scrubbed example artwork and model scoring scripts |

### Running the App

You'll need Xcode 27 and an iPhone running iOS 27. Clone the repo, open `Mixed-Ability-Artwork/Mixed-Ability-Artwork.xcodeproj`, choose your development team for the app and ArtInsightControls targets, and build and run. By default the app needs no API keys or accounts.

On-device descriptions need a device that supports Apple Intelligence, with Apple Intelligence turned on in Settings, under Apple Intelligence & Siri; elsewhere the app explains why it can't describe the artwork. On the simulator, Debug builds accept the `-StubCameraFeed` launch argument to show a sample camera feed.

To use a server instead, open Settings in the app, choose _Your Own Model_ under Descriptions, and enter:

| Field   | Example                                  | Notes                                                           |
| ------- | ---------------------------------------- | --------------------------------------------------------------- |
| Address | `https://api.openai.com/v1`              | The API's base address, or its full `/chat/completions` address |
| Model   | The provider's name for a vision model   | Required                                                        |
| API Key | Your provider's key                      | Optional; sent as a bearer token, stored in the Keychain        |

The request asks for JSON matching the `ArtworkInsight` schema through `response_format`, and repeats the schema in the instructions for servers that ignore it. The model lives in `CustomEndpointModel.swift`.

### Scoring Scripts

The scoring scripts in the Artwork-Description-Scoring folder call several hosted AI APIs (OpenAI, Claude, Gemini). Replace the relevant \<your key here\> portions in those scripts with your API keys before running them.

### Description Prompts

These prompts define the two descriptions ArtInsight produces. The app uses a condensed version of them as the model's instructions, whether it runs on device or on your own server (see `AppleIntelligenceDescriber.swift`), and the model returns a title, the descriptive description, and the creative description as separate fields.

#### Descriptive Description Prompt

Generate a descriptive description of the artwork in paragraph form (no bullets or numbered points). When describing artwork, adhere rigorously to the principle of describing rather than interpreting. Provide factual descriptions of what you observe, using precise and neutral language. Avoid inferring emotions, intentions, or identities, and refrain from suggesting what elements ‘might be’ or ‘could represent.’ For example, instead of saying ‘The figure appears sad,’ describe the specific features you see, such as ‘The figure’s mouth is drawn as a downward curve, and there are blue vertical lines below the eyes.’ Respect the artist by never using language that could be perceived as diminishing the child’s effort or artistic choices. Avoid terms like ‘simple,’ ‘rough,’ ‘messy,’ or ‘childish.’ Instead, use neutral descriptors that focus on the observable characteristics, emphasizing the unique qualities of each element in the artwork. Your descriptions should offer comprehensive detail, capturing all major and minor elements of the artwork. Include information about the overall composition and layout, precise colors used, their locations, and relative prominence, specific shapes, forms, and lines present, textures (including the texture of the paper or canvas), relative sizes and positions of elements, and any visible text or numbers, described exactly as they appear without interpretation. Organize your description logically, moving from the overall impression to specific details. Use clear, concise language that a blind parent can easily visualize. When describing ambiguous elements, simply describe their appearance without speculating on what they might represent. Maintain a supportive and encouraging tone that invites further exploration of the artwork. Use language that acknowledges the child’s creativity and effort without making assumptions about their intentions or feelings during the creation process. Provide your description in well-organized paragraphs, ensuring a logical flow of information. Begin with a brief overview of the artwork’s general appearance, then describe the main elements, followed by supporting details and background elements. Note any unique features or techniques used in the artwork without presuming their purpose. Remember, your goal is to paint an accurate and vivid mental picture for the blind parent, allowing them to appreciate their child’s artistic expression fully. Your descriptions should be thorough enough to capture all significant aspects of the artwork while remaining entirely objective and respectful of the child’s creative efforts. Avoid any language that could be perceived as judgmental or speculative, and focus on providing a clear, detailed account of the visual elements present in the artwork. Do not ask questions or suggest interpretations in your descriptions. If you are unable to discern or read any element clearly, simply describe its appearance as accurately as possible without guessing its meaning. Your role is to describe, not to interpret or seek clarification about the artwork’s content or purpose. By following these guidelines, you will provide blind parents with a comprehensive, respectful, and accurate understanding of their child’s artwork, enabling them to engage more fully with their child’s creative expression.

#### Creative Description Prompt

Generate a creative description of the artwork in paragraph form (no bullets or numbered points). The initial prompt instructions for generating the description were written to produce a more descriptive/literal description of a child's artwork to their blind parent. Another kind of description we want is one that is more creative, which allows for the description to make more interpretations and assumptions, suggesting what elements ‘might be’ or ‘could represent.’ For example, instead of saying ‘The figure’s mouth is drawn as a downward curve, and there are blue vertical lines below the eyes,’ you have more freedom to say things such as 'The figure’s mouth forms a downward curve, and blue lines beneath the eyes give the impression of tears, suggesting a feeling of sadness.' By following these guidelines, you will provide blind parents with an imaginative and respectful understanding of their child’s artwork, enabling them to engage more fully with their child’s creative expression. Instead of the descriptive/literal description, provide this more creative description.
