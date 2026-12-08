{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR5 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
{% macro group(valid, suffix, tail) %}
{% set fullrows = valid // 128 %}
{% set totalrows = (2 * out0_d1 + 127) // 128 %}
{% if fullrows > 0 %}
    SET LR4 CR0 ;;
full_{{ suffix }}:
    {{ row(cr.full ~ '.L') }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.group_full if suffix == 'pair' else cr.odd_full }} full_{{ suffix }} ;;
{% endif %}
{% if valid % 128 %}
    {{ row(tail ~ '.L') }}
{% endif %}
{% if totalrows > (valid + 127) // 128 %}
    SET LR4 CR0 ;;
pad_{{ suffix }}:
    {{ row(cr.zero_mask ~ '.L') }}
    INC LR4 1 ;;
    BLT.S LR4 {{ lr.odd_padding }} pad_{{ suffix }} ;;
{% endif %}
{% endmacro %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ lr.fast_limit }} fast_loop{% endif %} ;;
{% endmacro %}
{% if (2 * out0_d1) % 128 == 0 and out0_d3 % 2 == 0 %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 * (out0_d3 // 2) * (2 * out0_d1 // 128) > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
{% if out0_d3 // 2 > 0 %}
    SET LR3 CR0 ;;
pair:
    {{ group(2 * out0_d1, 'pair', cr.group_tail) }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.pair_count }} pair ;;
{% endif %}
{% if out0_d3 % 2 %}
    {{ group(out0_d1, 'odd', cr.odd_tail) }}
{% endif %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.outer_count }} outer ;;
    HALT ;;
{% endif %}
