{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro group(odd, label) %}
{% set count = out0_d1 if odd else 2 * out0_d1 %}
{% set full = count // 128 %}
{% set rem = count % 128 %}
{% set total = ((2 * out0_d1 + 255) // 256) * 2 %}
{% if full %}
    SET LR3 CR0 ;;
{{ label }}:
    {{ row('CR15.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.odd_full_limit if odd else cr.full_limit }} {{ label }} ;;
{% endif %}
{% if rem %}
    {{ row((cr.odd_tail if odd else cr.tail) ~ '.L') }}
{% endif %}
{% set zeros = total - full - (1 if rem else 0) %}
{% if odd and zeros > 32 %}
    SET LR6 CR0 ;;
zero_loop:
    SET LR4 LR1 ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 LR7 zero_loop ;;
{% else %}
{% for i in range(zeros) %}
    SET LR4 LR1 ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endfor %}
{% endif %}
{% endmacro %}
{% if out0_d2 % 2 == 0 and out0_d1 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast_contiguous:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR9 fast_contiguous ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% elif out0_d2 % 2 == 0 and 2 * out0_d1 < 128 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast_loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    SET LR4 LR1 ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR2 {{ cr.groups_minus_one }} fast_loop ;;
{% elif out0_d2 % 2 == 0 %}
group_loop:
    {{ group(false, 'full_loop') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups_minus_one }} group_loop ;;
{% else %}
batch_loop:
{% if out0_d2 > 1 %}
    SET LR2 CR0 ;;
outer_loop:
    {{ group(false, 'full_loop') }}
    INC LR2 1 ; BLT.S LR2 LR8 outer_loop ;;
{% endif %}
    {{ group(true, 'odd_loop') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.outer_minus_one }} batch_loop ;;
{% endif %}
    HALT ;;
