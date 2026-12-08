{% if out0_d3 % 2 == 0 and out0_d2 <= 64 %}
{% macro step(last) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.limit }} loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR6 1 ;;
{% if out0_d1 * out0_d0 * (out0_d3 // 2) > 1 %}
loop:
    {{ step(false) }}
{% endif %}
    {{ step(true) }}
{% else %}
{% macro run(n, mask, tag) %}
{% if n > 0 %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
{% if n > 1 %}    INC LR8 {{ n - 1 }} ;;{% endif %}
run_{{ tag }}:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR9 1 {% if n > 1 %}; BLT.S LR9 LR8 run_{{ tag }}{% endif %} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
channel_loop:
{% if out0_d3 // 2 > 0 %}
    SET LR11 CR0 ;;
group_loop:
    {{ run((2 * out0_d2 - 1) // 128, cr.full, 'normal_full') }}
    {{ run(1, cr.tail, 'normal_tail') }}
    INC LR11 1 ; BLT.S LR11 {{ cr.group_last }} group_loop ;;
{% endif %}
{% if out0_d3 % 2 %}
    {{ run((out0_d2 - 1) // 128, cr.full, 'odd_full') }}
    {{ run(1, cr.odd_tail, 'odd_tail') }}
    {{ run((2 * out0_d2 + 127) // 128 - (out0_d2 + 127) // 128, cr.zero, 'odd_zero') }}
{% endif %}
    INC LR12 1 ; BLT.S LR12 {{ cr.last }} channel_loop ;;
    HALT ;;
{% endif %}
