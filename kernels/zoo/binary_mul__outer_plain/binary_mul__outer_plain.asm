{% macro product(ra, ds) %}
    MULT.RC.VV LR0 {{ ra }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 {{ chunks }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
{% for c in range(chunks) %}
{% set ra = 'R0' if c % 2 == 0 else 'R1' %}
{% set next_ra = 'R1' if c % 2 == 0 else 'R0' %}
{% set ds = cr.tail if loop.last else cr.full %}
    SUB LR2 LR3 {{ cr.chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
spatial_{{ c }}:
    {{ product(ra, ds) }} ; INC LR1 {{ chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR1 {{ cr.cutoff }} spatial_{{ c }} ;;
    {{ product(ra, ds) }} {% if not loop.last %}; INC LR3 1 ; ADD LR1 LR3 CR1 ; LD.MULT {{ next_ra }} LR3 {{ cr.in1 }} {% endif %} ;;
{% endfor %}
    HALT ;;
