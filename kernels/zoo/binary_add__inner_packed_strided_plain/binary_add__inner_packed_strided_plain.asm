{% macro gather_chunk(i, valid) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 {{ valid - 1 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather_{{ i }}:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR12 1 ;;
    ADDBI LRD2 1 ; INC LR5 {{ in0_d0 }} ;;
    BLT.S LR5 LR15 no_carry_{{ i }} ;;
    DEC LR5 128 ; INC LR4 1 ;;
no_carry_{{ i }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR12 LR13 gather_{{ i }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    INC LR5 {{ in0_d0 }} ;;
    BLT.S LR5 LR15 final_no_carry_{{ i }} ;;
    DEC LR5 128 ; INC LR4 1 ;;
final_no_carry_{{ i }}:
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail ~ '.L' if valid < 128 else 'CR15.L' }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if valid < 128 else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
{% endmacro %}
    INC LR15 128 ; SET LR11 CR0 ; SET LR6 CR0 ;;
batch:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
column:
    SET LR4 LR7 ; ADD LR5 LR8 LR11 ;;
    BLT.S LR5 LR15 aligned ;;
    DEC LR5 128 ; INC LR4 1 ;;
aligned:
{% for i in range((out0_d1 + 127) // 128) %}
    {{ gather_chunk(i, [128, out0_d1 - 128 * i] | min) }}
{% endfor %}
    INC LR10 1 ; ADD LR7 LR7 {{ cr.row_step }} ; INC LR8 {{ (in0_d0 * in0_d1) % 128 }} ;;
    BLT.S LR8 LR15 no_column_carry ;;
    DEC LR8 128 ; INC LR7 1 ;;
no_column_carry:
    BLT.S LR10 LR9 column ;;
    INC LR11 1 ;;
    BLT.S LR11 LR1 batch ;;
    HALT ;;
