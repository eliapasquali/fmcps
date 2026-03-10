= Safety properties

A safety property indicates a requirement for the executions of the system, which should not reach some undesirable states. In the context of formal verification, safety properties are expressed as invariants that must be satisfied by every execution of the system.

Checking every execution of the system, in general, is not feasible due to the infinite number of possible executions, but it is decidable for finite-state systems. We do an _on-the-fly enumerative search_ because we reduce the invariant verification problem to a graph visit one without building it explicitly and exploring only as much as needed.

To surpass this limitation we check if a property $phi$ is an invariant of a transition system $T$ if and only if the negation of the property $not phi$ is *not reachable*.

== Implementation

The request was to implementat the function `check_explain_inv_spec` that checks if `spec` is satisfied and if not it returns a counterexample, which is done in the helper function `build_counterexample`. This is done through a symbolic approach with a breadth-first search.

=== check_explain_inv_spec()

First the function loads the model in finite-state machine form and then converts the invariant to BDD form. Then it starts with a _Symbolic Breadth-First-Search_ algorithm

```python
fsm_model = pynusmv.glob.prop_database().master.bddFsm
bdd_phi = spec_to_bdd(fsm_model, spec)
bdd_not_phi = ~bdd_phi
reach = fsm_model.init
new = fsm_model.init
trace = [fsm_model.init]
while not new.is_false():
  if new.intersected(bdd_not_phi):
    counterexample = build_counterexample(fsm_model, new, bdd_not_phi, trace)
    return False, counterexample
  post = fsm_model.post(new)
  new = post - reach
  trace.append(new)
  reach = reach + new
return True, None
```

The `trace` list is initialized to track the exploration process. The search begins from the model's initial state and goes on until no new states are found ($"New" eq.not emptyset$). When the intersection of $"New" sect phi$ is not empty, we have a reachable state that violates the invariant. Then the algorithm calls `build_counterexample` to construct a counterexample trace and returns it along with `False`.
If the search reach a point where no new states are found, then the function returns 'True' and no counterexample.

To go on the loop, the algorithm computes the successor states of the current states and filters out already visited states to progress on unvisited states, while also maintaining a complete record of explored paths by appending to `trace` the $"New"$ set at each iteration.

=== build_counterexample()

The function `build_counterexample` constructs a counterexample trace that demonstrates how the model violates a given invariant specification. This trace includes a sequence of states (and inputs if applicable) leading from the initial state to a state that violates the invariant.

```python
invalid_reachable = new & bdd_formula
invalid_state = fsm_model.pick_one_state(invalid_reachable)
counterexample = [invalid_state.get_str_values()]
next_state = invalid_state
pre_states = fsm_model.pre(next_state)
for current_state in reversed(trace[:-1]):
  counter_state = fsm_model.pick_one_state(current_state & pre_states)
  possible_inputs = fsm_model.get_inputs_between_states(counter_state, next_state)
  pick_one = fsm_model.pick_one_inputs(possible_inputs)
  counterexample.insert(0, pick_one.get_str_values())
  counterexample.insert(0, counter_state.get_str_values())
  next_state = counter_state
  pre_states = fsm_model.pre(next_state)
return counterexample
```

When the program enters this function it can be assumed that the model has already reached a state that violates the invariant, so it computes the set from where the violation is reachable ($"new" sect not phi$) and picks one of the violating states. Then it initializes the counterexample trace with the values of the violating state.

The function then backtracks through the trace (`for current_state in reversed(trace[:-1]`) to reconstruct the path leading to the violating state. At each step, it picks a state from the intersection of the current trace segment and the predecessor states, which are the states that can transition to the next state.

If the model includes inputs, it identifies valid inputs that trigger the transition between the current and next states. The function updates the trace and continues the loop until reaching an initial state. Finally, it returns the counterexample trace.
