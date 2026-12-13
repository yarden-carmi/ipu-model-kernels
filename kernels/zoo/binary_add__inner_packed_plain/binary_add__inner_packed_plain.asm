{% macro add(mask, prefetch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% macro group(n, mask, label) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if n <= 32 %}
{% for i in range(n) %}
    {{ add((mask if loop.last else cr.full) ~ '.L', not loop.last) }}
{% endfor %}
{% else %}
    SET LR5 {{ cr.oddblocks if label == 'oddchunks' else cr.blocks }} ;;
{{ label }}:
    DEC LR5 1 ;;
    BEQ LR5 CR0 {{ label }}_tail ;;
    {{ add(cr.full ~ '.L', true) }}
    BEQ LR0 CR0 {{ label }} ;;
{{ label }}_tail:
    {{ add(mask ~ '.L') }}
{% endif %}
{% endmacro %}
{% macro zeros(n) %}
{% if n <= 32 %}
{% for i in range(n) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add(cr.zero ~ '.L') }}
{% endfor %}
{% else %}
    SET LR5 {{ cr.zeroblocks }} ;;
zeros_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add(cr.zero ~ '.L') }}
    DEC LR5 1 ;;
    BNE LR5 CR0 zeros_loop ;;
{% endif %}
{% endmacro %}
    SET LR6 {{ cr.planes }} ;;
plane:
{% if out0_d2 // 2 > 0 %}
    SET LR3 {{ cr.groups }} ;;
group:
    {{ group((2 * out0_d3 + 127) // 128, cr.mask, 'chunks') }}
    DEC LR3 1 ;;
    BNE LR3 CR0 group ;;
{% endif %}
{% if out0_d2 % 2 %}
    {{ group((out0_d3 + 127) // 128, cr.oddmask, 'oddchunks') }}
    {{ zeros((2 * out0_d3 + 127) // 128 - (out0_d3 + 127) // 128) }}
{% endif %}
    DEC LR6 1 ;;
    BNE LR6 CR0 plane ;;
    HALT ;;
