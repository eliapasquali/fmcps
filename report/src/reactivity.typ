= Ractivity properties

Reactivity properties are a special class of LTL formulas and have the special form

$
  and.big_(i=1)^(n) (square diamond f_i arrow.r square diamond g_i)
$

where each $f_i$ and $g_i$ is a Boolean combination of base formulas with no temporal operators. Reactivity is a rich fragment of LTL, that can express many useful liveness requirements.

Also in this case, to prove that a property is satisfied it must hold for all possible executions of the system, so it is easier to prove that a property is not satisfied by finding a counterexample.

== Implementation

The request was to implementat the function `check_explain_react_spec` that checks if `spec` is satisfied and if not it returns a counterexample, which is done in the helper function `build_counterexample`. This is done with a symbolic approach.

Some of the functions provided where modified to return the elements needed for the reactivity verification.

=== check_explain_react_spec()

The function check_explain_react_spec determines whether a loaded SMV model satisfies a reactivity formula (spec). If the formula is not satisfied, it also provides a counterexample explaining why. The counterexample is a lasso-shaped execution trace that violates the formula.

```python
fsm_model = pynusmv.glob.prop_database().master.bddFsm
spec = parse_react(spec)
if spec is None:
  return None
reach, reached_frontiers = compute_reach(fsm_model)
for f, g in spec:
  bdd_f = spec_to_bdd(fsm_model, f)
  bdd_g = spec_to_bdd(fsm_model, g)
  bdd_not_g = ~bdd_g
  reachable, counterexample = check_repeatability(
    fsm_model, bdd_f, bdd_not_g, reach, reached_frontiers)
  if not reachable:
    return False, counterexample
return True, None
```

Start by checking if the formula is a valid reactivity formula, if not return None. This is done by the function `parse_react` that checks if the formula is in the correct form and it was modified to return a list the conjuncts of the full formula.

Then, the function computes the reachability set and the reached frontiers of the model using the helper function `compute_reach` that does a symbolic BFS exploration.

For each pair of formulas $f$ and $g$ in the reactivity formula, the function converts them to BDD form and checks if every "block" is repeatable using the helper function `check_repeatability`, with a symbolic repeatablity algorithm. In needs only one of this conjuncts not repeatable to conclude that the formula is not satisfied and then the function returns a counterexample.

If all the conjuncts are repeatable, then the function returns True and no counterexample.

=== compute_reach()

The function `compute_reach` computes the reachability set of those states that can be accessed from the initial states via transitions, and the reached frontiers of the model using a symbolic BFS algorithm.

```python
reach = fsm_model.init
new = fsm_model.init
reached_frontiers = [new]
while not new.is_false():
  post = fsm_model.post(new)
  new = post - reach
  reached_frontiers.append(new)
  reach = reach + new
return reach, reached_frontiers
```

This is similar to the one used in the invariant verification, here we keep track of the reached frontiers to use later in the repeatability check.

=== check_repeatability()

The function `check_repeatability` checks if a block of the reactivity formula is repeatable. It returns a boolean indicating whether the block is repeatable and a counterexample trace if it is not.

```python
recur = reach & bdd_f & bdd_g
while not recur.is_false():
  pre = fsm_model.pre(recur)
  new = pre & bdd_g
  pre_reach = pynusmv.dd.BDD.false()
  while not new.is_false():
    pre_reach = pre_reach + new
    if recur.entailed(pre_reach):
      counterexample = build_counterexample(
        fsm_model, recur, pre_reach, reached_frontiers)
      return False, counterexample
    pre = fsm_model.pre(new)
    new = (pre & bdd_g) - pre_reach
  recur = recur & pre_reach
return True, None
```

The function iterate over recur until it is empty or it reaches a fixed point.

These are the two possible outcomes because if the block is repeatable, then the function will reach a fixed point where a state is reachable from itself ($"Recur" in "PreReach"$) , so it will pass to `build_counterexample` to construct the counterexample trace and return it along with `False`. If the block is not repeatable, then the last $"Recur"$ set will become empty and the function will return `True` and no counterexample for this block.

=== build_counterexample()

The function `build_counterexample` constructs a counterexample trace that demonstrates how the model violates a given reactivity formula. This trace includes a sequence of states leading from the initial state to a state that violates the formula.

This construction is divided in three major parts: finding the _knot_, constructing the cycle trace (the _loop of the lasso_), and constructing the prefix trace (the _tail of the lasso_).

```python
counterexample = []

knot, loop_frontiers = find_knot(fsm_model, recur, pre_reach)
```

*find_knot()*

The _knot_ is the state where the cycle starts, and it is the first state that is reachable from itself. The function `find_knot` finds the knot and the frontiers of the loop and the reachability set that contains the knot.

```python
s = fsm_model.pick_one_state(recur)
R = pynusmv.dd.BDD.false()
while True:
  post = fsm_model.post(s)
  new = post & pre_reach
  loop_frontiers = [new]
  while not new.is_false():
    R = R + new
    post = fsm_model.post(new)
    new = post & pre_reach
    new = new - R
    loop_frontiers.append(new)
  R = R & recur
  if s.entailed(R):
    return s, loop_frontiers
  else:
    s = fsm_model.pick_one_state(R)
```

*Trace construction*

The constructions of the two parts of the trace are similar, they backtrack from the knot starting from different frontiers. The cycle trace is constructed from the knot to the frontier of the loop, picking the predecessor state and the input that leads to the knot; the prefix trace from the knot to the reachability set.

For either the loop frontiers and the reached frontiers, the function filters them to keep only the ones relevant for the trace construction.

States and inputs are picked in a similar way to the invariant verification. The insertion of the states and inputs in the trace is done in position 0 to keep the trace in the right order, while frontiers are iterated in reverse order.

*Cycle trace*

```python
valid_loop_frontiers = []
for frontier in loop_frontiers:
  if knot.entailed(frontier):
    valid_loop_frontiers.append(frontier)
    break

cycle_trace = [knot.get_str_values()]
curr_state = knot
for loop_frontier in reversed(valid_loop_frontiers[:-1]):
  pre_states = fsm_model.pre(curr_state) & loop_frontier
  picked_pre_state = fsm_model.pick_one_state(pre_states)
  possible_inputs = fsm_model.get_inputs_between_states(pre_states, curr_state)
  picked_input = fsm_model.pick_one_inputs(possible_inputs)
  cycle_trace.insert(0, picked_input.get_str_values())
  cycle_trace.insert(0, picked_pre_state.get_str_values())
```

*Prefix trace*

```python
valid_reach_frontiers = []
for frontier in reached_frontiers:
  if knot.entailed(frontier):
    valid_reach_frontiers.append(frontier)
    break

prefix_trace = []
curr_state = knot
for reach_frontier in reversed(valid_reach_frontiers[:-1]):
  pre_states = fsm_model.pre(curr_state) & reach_frontier
  picked_pre_state = fsm_model.pick_one_state(pre_states)
  possible_inputs = fsm_model.get_inputs_between_states(picked_pre_state, curr_state)
  picked_input = fsm_model.pick_one_inputs(possible_inputs)
  prefix_trace.insert(0, picked_input.get_str_values())
  prefix_trace.insert(0, picked_pre_state.get_str_values())
  curr_state = picked_pre_state
```

The full counterexample trace is the concatenation of the prefix trace and the cycle trace, and it is returned by the function.

```python
counterexample = prefix_trace + cycle_trace
return counterexample
```
