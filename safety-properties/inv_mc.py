import pynusmv
import sys


def spec_to_bdd(model, spec):
    """
    Return the set of states of `model` satisfying `spec`, as a BDD.
    """
    bddspec = pynusmv.mc.eval_ctl_spec(model, spec)
    return bddspec

def build_counterexample(fsm_model, new, bdd_formula, trace):
    """
    Return a counterexample for the violation of the invariant `bdd_formula`
    in the model `fsm_model`, starting from the set of states `new` and the
    trace `trace`.
    """

    # Pick an invalid state and add it to the counterexample
    invalid_reachable = new & bdd_formula  # & intersection
    invalid_state = fsm_model.pick_one_state(invalid_reachable)
    counterexample = [invalid_state.get_str_values()]
    # Now find the path to the invalid state
    # Start from the second last state in the trace and go backwards
    next_state = invalid_state
    pre_states = fsm_model.pre(next_state)
    
    # Remove the last state, as it is the invalid state
    for current_state in reversed(trace[:-1]):
        # Pick a state that can reach some state in pre_states from current_state
        # Such a state is in the intersection of current_state and pre_states
        counter_state = fsm_model.pick_one_state(current_state & pre_states)
        # If the model has inputs add those values to the counterexample, else the inputs are empty
        possible_inputs = fsm_model.get_inputs_between_states(counter_state, next_state)
        pick_one = fsm_model.pick_one_inputs(possible_inputs)
        counterexample.insert(0, pick_one.get_str_values())
        # Always add the state to the head of the counterexample trace list
        counterexample.insert(0, counter_state.get_str_values())
        # Repeat the process using the picked state as the next state and updating the pre_states
        next_state = counter_state
        pre_states = fsm_model.pre(next_state)
    
    return counterexample

def check_explain_inv_spec(spec):
    """
    Return whether the loaded SMV model satisfies or not the invariant
    `spec`, that is, whether all reachable states of the model satisfies `spec`
    or not. Return also an explanation for why the model does not satisfy
    `spec``, if it is the case, or `None` otherwise.

    The result is a tuple where the first element is a boolean telling
    whether `spec` is satisfied, and the second element is either `None` if the
    first element is `True``, or an execution of the SMV model violating `spec`
    otherwise.

    The execution is a tuple of alternating states and inputs, starting
    and ending with a state. States and inputs are represented by dictionaries
    where keys are state and inputs variable of the loaded SMV model, and values
    are their value.
    """

    # Set up the model as FSM, BDD for the invariant phi and its negation
    fsm_model = pynusmv.glob.prop_database().master.bddFsm
    # Return the set of inputs variables names (for later)
    fsm_model_input_vars = fsm_model.bddEnc.inputsVars
    bdd_phi = spec_to_bdd(fsm_model, spec)
    bdd_not_phi = ~bdd_phi  # ~ or - to negate something

    # Symbolic breadth-first search plus counterexample
    reach = fsm_model.init
    new = fsm_model.init
    trace = [fsm_model.init]  # keeps track of possible execution paths
    # Loop while there are new states to explore
    while not new.is_false():  # while new is not empty
        # If the intersection of new and not phi is not empty, there is at least one state that satisfies not phi and so a state that not satisfies the invariant is reachable
        if new.intersected(bdd_not_phi):  # if not empty
            # Build the counterexample trace
            counterexample = build_counterexample(fsm_model, new, bdd_not_phi, trace)
            return False, counterexample
        # Otherwise, compute the set of states that can be reached from new
        post = fsm_model.post(new)
        # Remove the states in reach as they are already explored
        new = post - reach  # new = Diff (post(new), reach)
        # Update the reach set and the trace
        trace.append(new)
        reach = reach + new  # reach = Union (reach, new)
    # If the loop ends, there are no states that satisfy not phi, so the invariant is satisfied
    # Return True and None because there is no counterexample
    return True, None

if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage:", sys.argv[0], "filename.smv")
        sys.exit(1)

    pynusmv.init.init_nusmv()
    filename = sys.argv[1]
    pynusmv.glob.load_from_file(filename)
    pynusmv.glob.compute_model()
    invtype = pynusmv.prop.propTypes['Invariant']
    for prop in pynusmv.glob.prop_database():
        spec = prop.expr
        if prop.type == invtype:
            print("Property", spec, "is an INVARSPEC.")
            res, trace = check_explain_inv_spec(spec)
            if res == True:
                print("Invariant is respected")
            else:
                print("Invariant is not respected")
                print(trace)
        else:
            print("Property", spec, "is not an INVARSPEC, skipped.")

    pynusmv.init.deinit_nusmv()
