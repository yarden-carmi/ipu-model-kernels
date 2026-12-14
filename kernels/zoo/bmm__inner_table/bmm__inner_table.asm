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
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.MAX ; DEC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR0 {{ cr.tmp }} ; INC LR1 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.SUB ; SET LR1 CR1 ; ACTIVATE.QUANTIZE generic {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
    INC LR1 4 ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR1 ;;
{% for i in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endfor %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
{% for i in range(6) %}
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
{% endfor %}
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD ; SET LR1 CR0 ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR7 CR0 ;;
plane:
    SET LR4 CR0 ; SET LR14 CR0 ;;
row:
    SET LR11 CR0 ; SET LR12 CR0 ;;
column:
    SET LR5 CR0 ; SET LR6 CR0 ; ADD LR13 LR7 LR14 ;;
{% if (k + 127) // 128 <= 32 %}
    SET LR10 CR1 ;;
    INC LR10 127 ;;
{% endif %}
batch:
    SET LR8 LR13 ; SET LR9 LR12 {% if (k + 127) // 128 > 32 %}; SET LR10 {{ cr.chunks }} {% endif %} ;;
{% if (k + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.weights }} ; INC LR8 1 ;;
{% for i in range((k + 127) // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR6 {{ cr.widths }}.{{ 'H' if loop.last else 'L' }} {% if not loop.last %}; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; INC LR9 1 {% else %}; INC LR5 1 ; ADD LR13 LR13 {{ cr.batchstep }} {% endif %} ;;
{% if not loop.last %}
    LD.MULT R0 LR9 {{ cr.weights }} ; INC LR8 1 ;;
{% endif %}
{% endfor %}
{% else %}
    BEQ LR10 CR1 first_tail ;;
    {{ dot('L', true) }}
    DEC LR10 1 ;;
rest:
    BEQ LR10 CR1 last ;;
    {{ dot('L', false) }}
    DEC LR10 1 ; B rest ;;
first_tail:
    {{ dot('H', true) }}
    B dot_done ;;
last:
    {{ dot('H', false) }}
dot_done:
{% endif %}
{% if (k + 127) // 128 > 32 %}
    INC LR5 1 ; ADD LR13 LR13 {{ cr.batchstep }} ;;
{% endif %}
    INC LR6 1 ; BEQ LR5 {{ cr.rowcounts }}.H last_store ;;
{% if (k + 127) // 128 > 32 %}
    SET LR10 CR1 ;;
    INC LR10 127 ;;
{% endif %}
    BLT.S LR6 LR10 batch ;;
    {{ store('L') }}
    INC LR2 1 ; SET LR6 CR0 ; B batch ;;
last_store:
    {{ store('H') }}
    INC LR2 1 ; INC LR11 1 ; ADD LR12 LR12 {{ cr.chunks }} ;;
    BLT.S LR11 LR15 column ;;
    ADD LR14 LR14 {{ cr.chunks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.rowcounts }}.L row ;;
    SUB LR7 LR13 LR14 ;;
    ADD LR7 LR7 {{ cr.chunks }} ;;
    BLT.S LR7 LR3 plane ;;
    HALT ;;
