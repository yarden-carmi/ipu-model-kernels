{% macro process(mask) %}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT R1 LR0 {{ cr.in1 }} ; MULT.VE LR1 CR1 0 LR1 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR0 ;;
    MULT.VE LR4 CR1 0 LR1 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR0 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    INC LR4 128 ;;
column:
{% set n = (out0_d1 + (128 // out0_d0) - 1) // (128 // out0_d0) %}
{% if n <= 32 %}
{% for i in range(n) %}
    {{ process(cr.tail ~ '.L' if i == n - 1 else 'CR15.L') }}
{% endfor %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d2 }} column ;;
{% else %}
    SET LR3 CR0 ;;
row:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT R1 LR0 {{ cr.in1 }} ; MULT.VE LR1 CR1 0 LR1 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR4 CR1 0 LR1 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B row ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR2 1 ;;
    INC LR0 1 ;;
    BLT.S LR2 {{ cr.out0_d2 }} column ;;
{% endif %}
    HALT ;;
