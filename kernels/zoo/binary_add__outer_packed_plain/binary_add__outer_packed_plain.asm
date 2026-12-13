{% macro rows(count, mask, label, limit='LR5') %}
{% if count > 0 %}
    SET LR8 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if count > 1 %}
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR8 1 ; BLT.S LR8 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endif %}
{% endmacro %}
    SET LR1 CR0 ; SET LR9 CR0 ;;
outer:
{% if out0_d1 <= 64 and out0_d2 % 2 == 0 %}
    SET LR10 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 > 2 %}
fast:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR10 LR7 fast ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% else %}
{% if out0_d2 // 2 > 0 %}
    SET LR10 CR0 ;;
group:
    {{ rows((2 * out0_d1 - 1) // 128, 'CR15.L', 'full_loop') }}
    {{ rows(1, cr.full_tail ~ '.L', 'full_tail') }}
    INC LR10 1 ; BLT.S LR10 LR11 group ;;
{% endif %}
{% if out0_d2 % 2 %}
    {{ rows((out0_d1 - 1) // 128, 'CR15.L', 'odd_loop', 'LR6') }}
    {{ rows(1, cr.odd_tail ~ '.L', 'odd_tail') }}
{% set zeros = ((2 * out0_d1 + 127) // 128) - ((out0_d1 + 127) // 128) %}
{% if zeros > 0 %}
    SET LR8 CR0 ;;
{% if zeros > 1 %}
zero_loop:
    SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR8 1 ; BLT.S LR8 LR12 zero_loop ;;
{% endif %}
    SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endif %}
{% endif %}
{% endif %}
    INC LR9 1 ; BLT.S LR9 LR13 outer ;;
    HALT ;;
