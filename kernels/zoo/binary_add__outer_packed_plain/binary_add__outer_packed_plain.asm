{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro fast(mask, prefetch, branch=false, limit=cr.pair_limit) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} {% if branch %}; BLT.S LR5 {{ limit }} pair_loop{% endif %}{% endif %} ;;
{% endmacro %}
{% set pack = [1, 128 // out0_d1] | max %}
{% if out0_d1 <= 128 and out0_d3 % pack == 0 %}
    DEC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 * (out0_d3 // pack) > 1 %}
pair_loop:
    {{ fast(cr.fullmask ~ '.L', true, true, lr.penultimate) }}
{% endif %}
    {{ fast(cr.fullmask ~ '.L', false) }}
    HALT ;;
{% elif out0_d1 <= 128 and (out0_d3 + pack - 1) // pack == 2 and out0_d3 % pack != 0 and out0_d0 * out0_d2 > 1 %}
    DEC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
pair_loop:
    {{ fast(cr.fullmask ~ '.L', true) }}
    {{ fast(cr.groupmask ~ '.L', true, true) }}
    {{ fast(cr.fullmask ~ '.L', true) }}
    {{ fast(cr.groupmask ~ '.L', false) }}
    HALT ;;
{% elif out0_d1 <= 128 and out0_d3 % pack != 0 and (out0_d3 + pack - 1) // pack <= 32 and out0_d0 * out0_d2 > 1 %}
    DEC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
pair_loop:
{% for i in range((out0_d3 + pack - 1) // pack - 1) %}
    {{ fast(cr.fullmask ~ '.L', true) }}
{% endfor %}
    {{ fast(cr.groupmask ~ '.L', true, true, lr.group_limit) }}
{% for i in range((out0_d3 + pack - 1) // pack - 1) %}
    {{ fast(cr.fullmask ~ '.L', true) }}
{% endfor %}
    {{ fast(cr.groupmask ~ '.L', false) }}
    HALT ;;
{% elif out0_d1 <= 128 %}
    SET LR3 {{ cr.width }} ; INC LR2 128 ;;
loop:
{% if out0_d3 % pack == 0 %}
    {{ add_row(cr.fullmask ~ '.L') }}
{% elif out0_d3 <= pack %}
    {{ add_row(cr.groupmask ~ '.L') }}
{% else %}
    DEC LR3 1 ;;
    BEQ LR3 CR0 last ;;
    {{ add_row(cr.fullmask ~ '.L') }}
    B next ;;
last:
    {{ add_row(cr.groupmask ~ '.L') }}
    SET LR3 {{ cr.width }} ;;
next:
{% endif %}
    BLT.S LR4 {{ cr.rows }} loop ;;
    HALT ;;
{% else %}
    INC LR2 128 ;;
outer:
    SET LR3 {{ cr.blocks }} ;;
loop:
    DEC LR3 1 ;;
    BEQ LR3 CR0 tail ;;
    {{ add_row('CR15.L') }}
    BEQ LR0 CR0 loop ;;
tail:
    {{ add_row(cr.tail ~ '.L') }}
    BLT.S LR4 {{ cr.rows }} outer ;;
    HALT ;;
{% endif %}
