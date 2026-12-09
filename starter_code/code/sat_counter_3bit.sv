/*
 * Module: sat_counter_3bit
 *
 * Description: Next-state logic of a 3-bit saturating counter (8-state FSM).
 *              Predicts taken when the top bit is 1 (states 4 to 7).
 *
 * Inputs:
 * 1) current state state_i
 * 2) real branch outcome taken_i
 * Outputs:
 * 1) next state next_state_o
 */

module sat_counter_3bit (
    // inputs
    input logic [2:0] state_i,
    input logic taken_i,

    // outputs
    output logic [2:0] next_state_o
);
    typedef enum logic [2:0] {
        NT3 = 3'b000,                     // strongest not taken
        NT2 = 3'b001,
        NT1 = 3'b010,
        NT0 = 3'b011,                     // weakest not taken
        T0  = 3'b100,                     // weakest taken
        T1  = 3'b101,
        T2  = 3'b110,
        T3  = 3'b111                      // strongest taken
    } state_t;

    always_comb begin
        case (state_t'(state_i))
            NT3:     next_state_o = taken_i ? NT2 : NT3;
            NT2:     next_state_o = taken_i ? NT1 : NT3;
            NT1:     next_state_o = taken_i ? NT0 : NT2;
            NT0:     next_state_o = taken_i ? T0  : NT1;
            T0:      next_state_o = taken_i ? T1  : NT0;
            T1:      next_state_o = taken_i ? T2  : T0;
            T2:      next_state_o = taken_i ? T3  : T1;
            T3:      next_state_o = taken_i ? T3  : T2;
            default: next_state_o = NT3;
        endcase
    end

endmodule : sat_counter_3bit
