{% macro advance(tag) %}
    INC LR10 1 ; BNE LR15 CR0 odd_{{ tag }} ;;
    INC LR15 1 ; BEQ LR0 CR0 advanced_{{ tag }} ;;
odd_{{ tag }}:
    SET LR15 CR0 ; INC LR9 1 ;;
    BNE LR10 {{ cr.in0_d3 }} advanced_{{ tag }} ;;
    SET LR10 CR0 ; SET LR9 CR0 ; INC LR11 1 ;;
advanced_{{ tag }}:
{% endmacro %}

phase:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ; SET LR14 CR0 ; BEQ LR12 CR0 phase_ready ;;
phase_init:
    {{ advance('init') }}
    INC LR14 1 ;;
    BLT.S LR14 LR12 phase_init ;;
phase_ready:
    SET LR13 CR0 ;;
position:
    SET LR2 LR11 ; BEQ LR15 CR0 lane_ready ;;
    ADD LR2 LR2 {{ cr.in0_d2 }} ;;
lane_ready:
    SET LR3 LR9 ; SET LR8 CR0 ;;
chunk:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
gather:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.step }} ; INC LR8 1 ;;
    DEC LR14 1 ; ADDBI LRD6 1 ; BEQ LR8 {{ cr.out0_d2 }} last_chunk ;;
    BNE LR14 CR0 gather ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BEQ LR0 CR0 chunk ;;
last_chunk:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR13 1 ;;
    BEQ LR13 {{ cr.out0_d1 }} next_phase ;;
    SET LR14 CR0 ;;
advance_position:
    {{ advance('pos') }}
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.out0_d0 }} advance_position ;;
    BEQ LR0 CR0 position ;;
next_phase:
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d0 }} phase ;;
    HALT ;;
