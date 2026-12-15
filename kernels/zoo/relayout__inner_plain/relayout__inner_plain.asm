{# Both layouts agree: walk each channel plane in row order. #}
{% macro copy(ds, loop) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.in0}} LR0 {% if loop == 'chunk' %}; INC LR3 1 ; BLT.S LR3 {{cr.chunks_limit}} chunk{% elif loop == 'group' %}; INC LR2 1 ; BLT.S LR2 {{cr.groups_limit}} group{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{cr.in0}} LR0 ;;
    DEC LR1 1 ; SET LR4 CR0 ;;
group:
{% if 1 < (in0_d3 + 127) // 128 <= 32 %}
{% for i in range((in0_d3 + 127) // 128 - 1) %}
    {{ copy(cr.full, '') }}
{% endfor %}
{% elif in0_d3 > 128 %}
    SET LR3 CR0 ;;
chunk:
    {{ copy(cr.full, 'chunk') }}
{% endif %}
    {{ copy(cr.tail, 'group') }}
    HALT ;;
