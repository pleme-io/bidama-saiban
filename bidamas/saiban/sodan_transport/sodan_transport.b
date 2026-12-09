@moduledoc """
saiban::sodan_transport — the trial's real voice: a judge that consults one
model through `sodan::bedrock`. The judge model NEVER learns who authored the
artifact: the prompt is built from the spec text and the artifact text alone,
which is `saiban::blind_context`'s shape made real on the wire. An answer
that does not parse as a sound verdict record answers nil, which
`saiban::judge` refuses as :bad_verdict — a transport that cannot speak the
protocol is refused, never guessed for.

    verdict_row?(verdict_of_text("{\"value\": \"pass\", \"confidence\": 0.9, \"evidence\": [\"ok\"]}")) #=> true
"""

use("moji", [:includes])
use("retsu", %i[first size])
use("saiban/core", %i[verdict verdict_row?])
use("sodan/bedrock", [:converse])
use("sodan/core", %i[refusal response response?])

@doc """
prompt_for: the blind trial's prompt: the spec, the artifact, and the
protocol the answer must follow. Nothing about any author, any gate, or any
earlier attempt appears, because nothing about them is passed in.

    includes(prompt_for("S", "A"), "SPEC") #=> true
"""
def prompt_for(spec_text, artifact_text)
  join_lines(
    [
      "You are a judge. You see ONLY a specification and an artifact produced against it.",
      "Decide whether the artifact satisfies the specification.",
      "Answer ONLY one JSON object, no prose, no code fence:",
      "{\"value\": \"pass\" | \"fail\" | \"abstain\", \"confidence\": <number 0.0-1.0>, \"evidence\": [<one or more short strings citing the artifact>]}",
      "\"abstain\" is for a specification the artifact cannot be judged against.",
      "",
      "SPECIFICATION:",
      spec_text,
      "",
      "ARTIFACT:",
      artifact_text
    ]
  )
end

@doc """
verdict_of_text: one model answer as a sound verdict record, or nil when the
answer does not speak the protocol (unparsable, a value outside the closed
set, a confidence outside 0 to 1, evidence that is not a list). Evidence
strings become [kind, text] rows, `:observed` for every one the judge cites.

    verdict_of_text("no json here").nil? #=> true
"""
def verdict_of_text(text)
  parsed = json_read(text or "") rescue nil
  if map?(parsed)
    v = parsed["value"]
    conf = parsed["confidence"]
    ev = parsed["evidence"]
    value = if v == "pass"
      :pass
    elsif v == "fail"
      :fail
    elsif v == "abstain"
      :abstain
    end
    rows = if list?(ev)
      map((s) -> [:observed, to_s(s)], filter((s) -> string?(s), ev))
    end
    candidate = if value.nil? or conf.nil? or rows.nil?
      nil
    else
      verdict(value, conf, rows)
    end
    if verdict_row?(candidate)
      candidate
    end
  end
end

@doc """
consult: one blind trial through the Bedrock plane: `[verdict_or_nil,
tokens_in, tokens_out]`. A refusal from the plane answers `[nil, 0, 0]` — the
caller sees no verdict, never a guessed one.

    size(consult({access_key: nil, secret_key: nil, session_token: nil, region: "us-east-2"}, "m", "S", "A")) #=> 3
"""
def consult(creds, model, spec_text, artifact_text)
  answer_of(
    converse(creds, model, [[:user, prompt_for(spec_text, artifact_text)]])
  )
end

@doc """
answer_of: one plane answer as `[verdict_or_nil, tokens_in, tokens_out]`: a
response record yields its parsed verdict and its token counts; anything
else, a refusal included, yields `[nil, 0, 0]`.

    answer_of(response("no json", 5, 2, 0, nil)) #=> [nil, 5, 2]
"""
def answer_of(r)
  if response?(r)
    [verdict_of_text(r.text), r.input_tokens, r.output_tokens]
  else
    [nil, 0, 0]
  end
end

test "consult without credentials answers no verdict, no tokens, no network", {
  kind: :integration,
  allow: %i[clock network]
}
  r = consult(
    {access_key: nil, secret_key: nil, session_token: nil, region: "us-east-2"},
    "global.amazon.ergo-1.0",
    "the spec",
    "the artifact"
  )
  assert r == [nil, 0, 0]
end

test "a protocol-speaking answer becomes a verdict; anything else stays nil"
  v = verdict_of_text("{\"value\": \"fail\", \"confidence\": 0.8, \"evidence\": [\"missing empty case\"]}")
  assert v.value == :fail
  assert v.confidence == 0.8
  assert first(v.evidence_rows) == [:observed, "missing empty case"]
  assert verdict_of_text("I think it works!").nil?
  assert verdict_of_text("{\"value\": \"maybe\", \"confidence\": 0.5, \"evidence\": []}").nil?
  assert verdict_of_text("{\"value\": \"pass\", \"confidence\": 2, \"evidence\": []}").nil?
  assert includes(prompt_for("the spec", "the diff"), "SPECIFICATION")
  assert not includes(prompt_for("the spec", "the diff"), "ergo")
end

test "answer_of keeps a response's verdict and tokens and drops anything else"
  [
    v,
    tin,
    tout
  ] = answer_of(
    response(
      "{\"value\": \"pass\", \"confidence\": 1, \"evidence\": [\"ok\"]}",
      12,
      4,
      0,
      80
    )
  )
  assert v.value == :pass
  assert [tin, tout] == [12, 4]
  assert answer_of(response("prose", 7, 3, 0, nil)) == [nil, 7, 3]
  assert answer_of(refusal(:no_credentials, "none")) == [nil, 0, 0]
  assert answer_of(nil) == [nil, 0, 0]
end

test "verdict_of_text reads an abstention and refuses an absent or listless answer"
  assert verdict_of_text(nil).nil?
  assert verdict_of_text("").nil?
  assert verdict_of_text("{\"value\": \"pass\", \"confidence\": 0.5, \"evidence\": \"ok\"}").nil?
  assert verdict_of_text("[1, 2]").nil?
  abstained = verdict_of_text("{\"value\": \"abstain\", \"confidence\": 0.2, \"evidence\": []}")
  assert abstained.value == :abstain
  assert abstained.evidence_rows == []
end
