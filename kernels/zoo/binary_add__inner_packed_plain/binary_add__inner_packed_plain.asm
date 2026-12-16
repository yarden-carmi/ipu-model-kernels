{% set nblocks = (out0_d2 * out0_d3 + 127) // 128 %}
{% if nblocks > 1 and nblocks <= 32 and (out0_d2 * out0_d3) % 128 != 0 %}
{% macro packed_row(mask, prefetch, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %} ; BLT.S LR1 {{ cr.channel_limit }} channel_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 > 1 %}
channel_loop:
{% for i in range(nblocks) %}
    {{ packed_row(cr.tail ~ '.L' if i == nblocks - 1 else 'CR15.L', true, i == nblocks - 1) }}
{% endfor %}
{% endif %}
{% for i in range(nblocks) %}
    {{ packed_row(cr.tail ~ '.L' if i == nblocks - 1 else 'CR15.L', i != nblocks - 1) }}
{% endfor %}
    HALT ;;
{% elif out0_d2 * out0_d3 <= 128 or (out0_d2 * out0_d3) % 128 == 0 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 * out0_d3 + 127) // 128) > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    HALT ;;
{% else %}
{% macro add_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
{% endmacro %}
    INC LR2 128 ;;
outer:
    SET LR3 {{ cr.blocks }} ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 1 ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; BEQ LR3 CR0 tail ;;
    {{ add_row('CR15.L') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BEQ LR0 CR0 loop ;;
tail:
    {{ add_row(cr.tail ~ '.L') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR4 {{ cr.rows }} outer ;;
    HALT ;;
{% endif %}
