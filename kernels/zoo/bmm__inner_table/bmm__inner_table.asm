{% macro dot(half, first) %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR6 {{ cr.widths }}.{{ half }} ; INC LR8 1 ; INC LR9 1 ;;
{% endmacro %}
{% macro store(half) %}
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE generic {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ;;
tile:
    SET LR6 CR0 ;;
column:
    SET LR8 LR1 ; SET LR9 CR0 ; SET LR10 {{ cr.chunks }} ;;
{% if (k + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.weights }} ;;
    INC LR8 1 ; INC LR9 1 ;;
{% for i in range((k + 127) // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR6 {{ cr.widths }}.{{ 'H' if loop.last else 'L' }} {% if not loop.last %}; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 {% endif %} ;;
    {% if not loop.last %}LD.MULT R0 LR9 {{ cr.weights }} ;; INC LR8 1 ; INC LR9 1 ;;{% endif %}
{% endfor %}
    B column_done ;;
{% else %}
    BEQ LR10 CR1 first_tail ;;
    {{ dot('L', true) }}
    DEC LR10 1 ; B rest_dispatch ;;
first_tail:
    {{ dot('H', true) }}
    B column_done ;;
rest_dispatch:
    BEQ LR10 CR1 last_chunk ;;
    {{ dot('L', false) }}
    DEC LR10 1 ; B rest_dispatch ;;
last_chunk:
    {{ dot('H', false) }}
{% endif %}
column_done:
    ADD LR1 LR1 {{ cr.chunks }} ; INC LR6 1 ; INC LR4 1 ;;
    BEQ LR4 {{ cr.out0_d2 }} last_store ;;
    INC LR11 128 ;;
    BLT.S LR6 LR11 column ;;
    DEC LR11 128 ;
    {{ store('L') }}
    INC LR2 1 ; B tile ;;
last_store:
    DEC LR11 128 ;
    {{ store('H') }}
    INC LR2 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows }} row ;;
    HALT ;;
