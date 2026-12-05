{% macro row(first, edge) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR8 LR7 ;;
    DEC LR8 1 ;;
{% for x in range(2 if edge else 3) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first and loop.first else '' }} LR2 {{ cr.one }}.L ; INC LR8 1 {% if loop.first %}; INC LR4 1 {% endif %};;
{% endfor %}
{% endmacro %}
{% macro column(edge, tag) %}
    SET LR2 CR0 ; SET LR4 LR1 ;;
    {{ row(true, edge) }}
    {{ row(false, edge) }}
    SET LR4 LR1 ; INC LR2 1 ;;
    INC LR4 1 ;;
vert_{{ tag }}:
    {{ row(true, edge) }}
    {{ row(false, edge) }}
    {{ row(false, edge) }}
    DEC LR4 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d2 }} vert_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
channel:
    SET LR7 CR0 ; SET LR5 CR1 ;;
    {{ column(true, 'edge') }}
    INC LR7 1 ;;
column:
    {{ column(false, 'inner') }}
    INC LR7 2 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d3 }} column ;;
    ADD LR1 LR1 {{ cr.in0_d2 }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.rows }} channel ;;
    HALT ;;
