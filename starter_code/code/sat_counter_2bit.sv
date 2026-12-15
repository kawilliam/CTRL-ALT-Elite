/*
 * Module: sat_counter_2bit
 *
 * Description: Next-state logic of a 2-bit saturating counter (4-state FSM).
 *              Predicts taken when the top bit is 1 (WEAK_T, STRONG_T).
 *
 * Inputs:
 * 1) current state state_i
 * 2) real branch outcome taken_i
 * Outputs:
 * 1) next state next_state_o
 */

`include "constants.svh"

module sat_counter_2bit (
    // inputs
    input logic [1:0] state_i,
    input logic taken_i,

    // outputs
    output logic [1:0] next_state_o
);
    typedef enum logic [1:0] {
        STRONG_NT = `CTR_STRONG_NT,       // strong not taken
        WEAK_NT   = `CTR_WEAK_NT,         // weak not taken
        WEAK_T    = `CTR_WEAK_T,          // weak taken
        STRONG_T  = `CTR_STRONG_T         // strong taken
    } state_t;

    always_comb begin
        case (state_t'(state_i))
            STRONG_NT: next_state_o = taken_i ? WEAK_NT  : STRONG_NT;
            WEAK_NT:   next_state_o = taken_i ? WEAK_T   : STRONG_NT;
            WEAK_T:    next_state_o = taken_i ? STRONG_T : WEAK_NT;
            STRONG_T:  next_state_o = taken_i ? STRONG_T : WEAK_T;
            default:   next_state_o = STRONG_NT;
        endcase
    end

endmodule : sat_counter_2bit
