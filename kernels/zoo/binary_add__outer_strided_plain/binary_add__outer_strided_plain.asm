{% set chunks = (out0_d2 + 127) // 128 %}
{% macro add_row(mask) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR5 LR1 ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR3 CR0 ;;
batch:
    SET LR2 LR3 ; SET LR4 CR0 ;;
pixel:
{% for c in range(chunks) %}
    {{ add_row(cr.tail if c == chunks - 1 else cr.full) }}
{% endfor %}
    INC LR2 {{ (out0_d0 - 1) * chunks }} ; INC LR4 1 ; BLT.S LR4 {{ cr.penultimate }} pixel ;;
    INC LR3 {{ chunks }} ; BLT.S LR3 {{ cr.batch_end }} batch ;;
    HALT ;;
