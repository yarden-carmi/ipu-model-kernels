{% macro product(ra, ds) %}
    MULT.RC.VV LR0 {{ ra }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 {{ chunks }}
{% endmacro %}
    SET LR4 CR0 ; SET LR0 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for c in range(chunks) %}
    SET LR5 CR0 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% if (inner - c * 128) > 2 %}
    DEC LR5 1 ;;
gather_{{ c }}:
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR5 {{ cr.single }}.L ; INC LR4 2 ; INC LR5 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ; BLT.S LR5 {{ cr.gather_tail_end if loop.last else cr.gather_full_end }} gather_{{ c }} ;;
    INC LR5 1 ;;
{% elif (inner - c * 128) == 2 %}
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR5 {{ cr.single }}.L ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    INC LR5 1 ;;
{% endif %}
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR5 {{ cr.single }}.L ; INC LR4 2 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.weights }} LR6 ; INC LR6 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR0 {{ cr.weights }} ;;
{% for c in range(chunks) %}
{% set ra = 'R0' if c % 2 == 0 else 'R1' %}
{% set next_ra = 'R1' if c % 2 == 0 else 'R0' %}
{% set ds = cr.tail if loop.last else cr.full %}
    SUB LR2 LR3 {{ cr.chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
spatial_{{ c }}:
    {{ product(ra, ds) }} ; INC LR1 {{ chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR1 {{ cr.cutoff }} spatial_{{ c }} ;;
    {{ product(ra, ds) }} {% if not loop.last %}; INC LR3 1 ; ADD LR1 LR3 CR1 ; LD.MULT {{ next_ra }} LR3 {{ cr.weights }} {% endif %} ;;
{% endfor %}
    HALT ;;
