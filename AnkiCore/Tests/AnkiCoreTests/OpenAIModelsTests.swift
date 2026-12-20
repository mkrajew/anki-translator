import Testing
@testable import AnkiCore

struct OpenAIModelsTests {
    @Test func defaultModelIsListedAndAcceptsNoReasoning() {
        let option = OpenAIModels.option(for: OpenAITranslationService.defaultModel)
        #expect(option?.supportsNoReasoning == true)
        #expect(OpenAIModels.all.first?.id == OpenAITranslationService.defaultModel)
    }

    @Test func solAndAstraNeedAtLeastLowReasoning() {
        for model in ["gpt-6.2-sol", "gpt-6.3-astra"] {
            #expect(OpenAIModels.option(for: model)?.supportsNoReasoning == false)
            // `none` is not offered: the lowest accepted effort is used instead.
            #expect(OpenAIModels.effort(preferred: "none", for: model) == "low")
            #expect(OpenAIModels.effort(preferred: "high", for: model) == "high")
        }
    }

    @Test func preferredEffortIsKeptWhenAccepted() {
        #expect(OpenAIModels.effort(preferred: "none", for: "gpt-6-luna") == "none")
        #expect(OpenAIModels.effort(preferred: "medium", for: "gpt-6.1-terra") == "medium")
    }

    @Test func unknownModelGetsNoEffort() {
        #expect(OpenAIModels.effort(preferred: "none", for: "my-custom-model") == nil)
    }

    @Test func effortsAreInAscendingOrderForEveryModel() {
        for option in OpenAIModels.all {
            #expect(option.efforts == OpenAIModels.allEfforts.filter(option.efforts.contains))
        }
    }
}
