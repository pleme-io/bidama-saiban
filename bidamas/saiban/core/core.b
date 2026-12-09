@moduledoc """
saiban::core — the trial's records, in their own level so the transport
levels can build verdicts without importing the package root (a level never
imports its ancestor). The root re-exports everything here.

    verdict_row?(verdict(:pass, 0.9, [])) #=> true
"""

@doc """
blind_context: what a judge receives: the spec text and a reference to the
artifact under trial. The record has NO field for the author's reasoning, a
conversation, or a prior attempt — what it cannot carry cannot leak.

    blind_context("the spec", "b3:art").artifact_ref #=> "b3:art"
"""
record blind_context(spec_text, artifact_ref)

@doc """
verdict: one judgment: `value` is one of `saiban::verdicts`, `confidence` a
float from 0 to 1, `evidence_rows` the [kind, text] pairs the verdict stands
on — an empty list is a refusal to judge on evidence, not a judge with none.

    verdict(:fail, 0.5, []).value #=> :fail
"""
record verdict(value, confidence, evidence_rows)

@doc """
verdicts: the closed set a verdict's value may take: the artifact passed or
failed its spec, or the judge abstained.

    verdicts == %i[pass fail abstain] #=> true
"""
def verdicts()
  %i[pass fail abstain]
end

@doc """
value?: whether `v` is one of `saiban::verdicts`. (`verdict?` itself is the
record's predicate.)

    value?(:abstain) #=> true
"""
def value?(v)
  v == :pass or v == :fail or v == :abstain
end

@doc """
verdict_row?: whether `v` is a sound verdict record: it IS a verdict record,
its value is in the closed set, its confidence is a number from 0 to 1, and
its evidence is a list.

    verdict_row?(verdict(:pass, 0.9, [])) #=> true
"""
def verdict_row?(v)
  verdict?(v) and
    value?(v.value) and
    number?(v.confidence) and
    v.confidence >= 0 and
    v.confidence <= 1 and
    list?(v.evidence_rows)
end

test "the empty and unsound verdicts are refused, the sound ones pass"
  assert value?(:pass)
  assert not value?(:maybe)
  assert verdict_row?(verdict(:abstain, 0.5, [[:observed, "nothing"]]))
  assert not verdict_row?(verdict(:pass, 1.5, []))
  assert not verdict_row?({value: :pass, confidence: 0.5, evidence_rows: []})
end

test "a blind context carries the spec and the artifact and nothing else"
  c = blind_context("the spec", "b3:art")
  assert blind_context?(c)
  assert c.spec_text == "the spec"
  assert c.artifact_ref == "b3:art"
  assert blind_context?({spec_text: "the spec", artifact_ref: "b3:art"}) ==
    false
  assert blind_context("", nil).spec_text == ""
end

test "every member of the verdict set is a value and nothing else is"
  assert filter(value?, verdicts) == verdicts
  assert verdict_row?(verdict(verdicts[2], 0.0, []))
  assert not value?(:skip)
end
