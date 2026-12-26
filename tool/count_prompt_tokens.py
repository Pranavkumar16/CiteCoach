"""Count new tokens if a single, warm Qwen context retains each prior turn."""
import json
import sys
from tokenizers import Tokenizer

tokenizer = Tokenizer.from_file(sys.argv[1])


def ids(text):
    return tokenizer.encode(text, add_special_tokens=False).ids


def cost(prior, new):
    # The Android bridge always decodes at least the final token for logits.
    matched = 0
    for a, b in zip(prior, new[:-1]):
        if a != b:
            break
        matched += 1
    return len(new) - matched


old_total = new_total = 0
for line in sys.stdin:
    question, answer, follow_up, first, second = json.loads(line)
    # Build 17 retained the prior prompt only, then rewrote both short
    # messages as plain text in a fresh user turn. These examples fit its cap.
    assert max(len(question), len(answer)) <= 120
    old_second = first.replace(
        'Question: ' + question,
        f'You: {question}\nThinkly: {answer}\nQuestion: {follow_up}',
    )
    before = cost(ids(first), ids(old_second))
    after = cost(ids(first) + ids(answer), ids(second))
    print(f'{question}  {before} -> {after}')
    old_total += before
    new_total += after
print(f'Total  {old_total} -> {new_total}')
