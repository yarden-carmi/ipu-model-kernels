    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 LR14 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
element:
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR8 LR3 LR15 ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; INC LR3 1 ; INC LR5 1 ; BLT.S LR3 LR12 no_input_carry ;;
    SET LR3 CR0 ; INC LR1 1 ;;
no_input_carry:
    BLT.S LR4 LR12 no_output_carry ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; SET LR9 LR2 ; INC LR2 1 ; SET LR4 LR14 ;;
no_output_carry:
    BLT.S LR5 {{ cr.width }} element ;;
{% if out0_d2 % 128 %}
    SET LR3 CR0 ; INC LR1 1 ;;
{% endif %}
    SET LR5 CR0 ; INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 {{ cr.row_count }} element ;;
{% if (out0_d1 * out0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; SET LR9 LR2 ; INC LR2 1 ; SET LR4 LR14 ;;
{% endif %}
{% if out0_d1 % 128 %}
    ADD LR2 LR2 {{ cr.output_skip }} ;;
{% endif %}
    SET LR6 CR0 ; BLT.S LR7 {{ cr.total_rows }} element ;;
    HALT ;;
