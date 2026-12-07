@moduledoc """
saiban (裁判) — the trial: a blind verdict on an artifact against its spec.

The judge sees the spec and the artifact reference, and NOTHING else: the
context record has no field an author's reasoning could travel through, so
context asymmetry is a property of the shape, not a promise of the caller.
`order_pair` swaps positions from a seeded stream, killing the position bias;
identity stays blind because the caller strips it before the artifact
reaches the transport. The transport is injected (a lambda of context and
reference), so the protocol tests without a model and runs against any.
Verdicts follow the plain return-shape convention: a closed set of keywords,
never a new type family.

    verdicts == %i[pass fail abstain] #=> true
"""

use("kyohi", [:refusal])
use("ran", %i[next_bool next_seed])
use("retsu", [:size])

@doc """
blind_context: what a judge receives: the spec text and a reference to the
artifact under trial. The record has NO field for the author's reasoning, a
conversation, or a prior attempt — what it cannot carry cannot leak.
"""
record blind_context(spec_text, artifact_ref)

@doc """
verdict: one judgment: `value` is one of `saiban::verdicts`, `confidence` a
float from 0 to 1, `evidence_rows` the [kind, text] pairs the verdict stands
on — an empty list is a refusal to judge on evidence, not a judge with none.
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

@doc """
judge: one trial: `[verdict, refusals]`. `transport` is a lambda of the
blind context and the artifact reference answering a verdict record; this
package never calls a model itself. A context that is not a
`blind_context`, or carries no spec, or names no artifact, is refused before
the transport runs; a transport answer that is not a sound verdict record is
refused after it. Every refusal is data (kyohi), never a throw: the caller
escalates on the kind.

    judge((c, r) -> verdict(:pass, 1.0, []), blind_context("spec", "ref"), "ref")[1] == []
      #=> true
"""
def judge(transport, context, artifact_ref)
  refused = context_refusals(context, artifact_ref)
  if size(refused) > 0
    [nil, refused]
  else
    answer = transport(context, artifact_ref)
    if verdict_row?(answer)
      [answer, []]
    else
      [
        nil,
        [
          refusal(
            :bad_verdict,
            "the transport's answer is not a sound saiban verdict record"
          )
        ]
      ]
    end
  end
end

@doc """
context_refusals: why a trial cannot run: the context is not a
`blind_context` record, its spec is empty, or it names no artifact.

    size(context_refusals(blind_context("", "ref"), "ref")) #=> 1
"""
def context_refusals(context, artifact_ref)
  found = []
  if blind_context?(context) == false
    found = append(
      found,
      [[:not_blind, "the context is not a saiban blind_context"]]
    )
  elsif context.spec_text.nil? or size(context.spec_text) == 0
    found = append(
      found,
      [[:no_spec, "the trial needs the spec the artifact is judged against"]]
    )
  end
  if artifact_ref.nil?
    found = append(found, [[:no_artifact, "the trial names no artifact"]])
  end
  found
end

@doc """
order_pair: `[a, b]` or `[b, a]`, chosen by a seeded coin, so a judge that
prefers the first position meets it half the time. The coin advances the seed
one step first (a raw seed's first draw is not uniform — measured 2026-12-07:
seeds 1..199 drew `true` 199 times raw, 106 times advanced); derive the seed
per pair (ran's `split_seed`), never `seed + 1`.

    order_pair("x", "y", 7) == %w[x y] #=> true
"""
def order_pair(a, b, seed)
  if next_bool(next_seed(seed))
    [a, b]
  else
    [b, a]
  end
end

@doc """
calibration: judge against gold, counted: `{agreed:, disagreed:, abstained:}`
over the pairs whose task matches. `judge_rows` and `gold_rows` are
`[task, value]` pairs; a judged `:abstain` counts as abstained even when the
gold disagrees, because an abstention is not an error to tune away — it is
the signal to escalate.

    calibration([["t", :pass]], [["t", :pass]])[:agreed] == 1 #=> true
"""
def calibration(judge_rows, gold_rows)
  counts = {agreed: 0, disagreed: 0, abstained: 0}
  reduce(
    fn(acc, jr)
      gold = retsu::find_first(
        (g) -> retsu::first(g) == retsu::first(jr),
        gold_rows
      )
      if gold.nil?
        acc
      elsif retsu::last(jr) == :abstain
        {**acc, abstained: acc[:abstained] + 1}
      elsif retsu::last(jr) == retsu::last(gold)
        {**acc, agreed: acc[:agreed] + 1}
      else
        {**acc, disagreed: acc[:disagreed] + 1}
      end
    end,
    counts,
    judge_rows
  )
end

test "the empty trial list answers zero everywhere"
  assert calibration([], []) == {agreed: 0, disagreed: 0, abstained: 0}
  assert calibration([], [["t", :pass]]) ==
    {agreed: 0, disagreed: 0, abstained: 0}
end

test "records carry their fields and no channel for reasoning"
  c = blind_context("the spec", "b3:art")
  assert blind_context?(c)
  assert c.spec_text == "the spec"
  assert c.artifact_ref == "b3:art"
  assert blind_context?({spec_text: "s"}) == false
  v = verdict(:pass, 0.9, [[:test, "all green"]])
  assert verdict?(v)
  assert v.confidence == 0.9
  assert retsu::first(v.evidence_rows) == [:test, "all green"]
end

test "the verdict value is a closed set"
  assert verdicts == %i[pass fail abstain]
  assert value?(:pass)
  assert value?(:fail)
  assert value?(:abstain)
  assert value?(:maybe) == false
  assert verdict_row?(verdict(:pass, 0.0, []))
  assert verdict_row?(verdict(:pass, 1.0, nil)) == false
  assert verdict_row?(verdict(:skip, 0.5, [])) == false
  assert verdict_row?(verdict(:pass, 1.5, [])) == false
end

test "judge refuses a broken context as data, before any transport runs"
  [v1, r1] = judge((_c, _r) -> verdict(:pass, 1.0, []), "not a context", "ref")
  assert v1.nil?
  assert retsu::first(r1) ==
    [:not_blind, "the context is not a saiban blind_context"]
  [
    v2,
    r2
  ] = judge(
    (_c, _r) -> verdict(:pass, 1.0, []),
    blind_context("", "ref"),
    "ref"
  )
  assert v2.nil?
  assert retsu::first(r2) ==
    [:no_spec, "the trial needs the spec the artifact is judged against"]
  [
    v3,
    r3
  ] = judge((_c, _r) -> verdict(:pass, 1.0, []), blind_context("s", "ref"), nil)
  assert v3.nil?
  assert retsu::first(r3) == [:no_artifact, "the trial names no artifact"]
end

test "judge passes a sound transport answer through and refuses an unsound one"
  [
    v,
    refusals
  ] = judge(
    (_c, _r) -> verdict(:fail, 0.75, [[:gate, "mutation-kill fell"]]),
    blind_context("the spec", "ref"),
    "ref"
  )
  assert v == verdict(:fail, 0.75, [[:gate, "mutation-kill fell"]])
  assert refusals == []
  [
    bad,
    found
  ] = judge((_c, _r) -> {value: :pass}, blind_context("the spec", "ref"), "ref")
  assert bad.nil?
  assert found ==
    [
      [
        :bad_verdict,
        "the transport's answer is not a sound saiban verdict record"
      ]
    ]
end

test "order_pair is a seeded coin: stable per seed, both sides over seeds"
  assert order_pair("x", "y", 42) == %w[y x]
  assert order_pair("x", "y", 42) == order_pair("x", "y", 42)
  heads = size(
    filter(
      (s) -> order_pair("x", "y", s)[0] == "x",
      map((s) -> s, range(1, 200))
    )
  )
  assert heads > 60
  assert heads < 140
end

test "calibration counts agreement, disagreement and abstention by task"
  judge_rows = [["a", :pass], ["b", :fail], ["c", :abstain], ["d", :fail]]
  gold_rows = [["a", :pass], ["b", :pass], ["c", :pass], ["z", :pass]]
  assert calibration(judge_rows, gold_rows) ==
    {agreed: 1, disagreed: 1, abstained: 1}
end
