{% macro dot(half, first, label) %}
    {# Hold the weight row across all independent dots in this tile. #}
    ADD LR8 LR13 LR1 ; ADD LR9 LR12 LR1 ; SET LR6 CR0 ;;
    LD.MULT R0 LR9 {{ cr.weights }} ; DEC LR6 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; BLT.S LR10 LR6 {{ label }}_tail ;;
{{ label }}_body:
    ADD LR8 LR8 {{ cr.batchstep }} ; INC LR6 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR6 {{ cr.widths }}.{{ half }} ; BLT.S LR6 LR10 {{ label }}_body ;;
{{ label }}_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR6 {{ cr.widths }}.{{ half }} ; INC LR6 1 ; INC LR1 1 ;;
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
    SET LR5 {{ cr.rowcounts }}.H ; ADD LR13 LR7 LR14 ;;
tile:
    SET LR10 CR0 ; SET LR1 CR0 ;;
    INC LR10 65 ;;
    BLT.S LR5 LR10 short_tile ;;
    DEC LR10 4 ; B chunks ;;
short_tile:
    SET LR10 LR5 ;;
    DEC LR10 3 ;;
chunks:
{% if k <= 128 %}
    {{ dot('H', true, 'only_chunk') }}
{% else %}
    {{ dot('L', true, 'first_chunk') }}
    SET LR9 {{ cr.chunks }} ;;
    DEC LR9 1 ;;
    BEQ LR1 LR9 last_chunk ;;
middle_chunk:
    {{ dot('L', false, 'middle') }}
    SET LR9 {{ cr.chunks }} ;;
    DEC LR9 1 ;;
    BLT.S LR1 LR9 middle_chunk ;;
last_chunk:
    {{ dot('H', false, 'last') }}
{% endif %}
    ADD LR13 LR8 {{ cr.batchstep }} ; DEC LR1 1 ;;
    SUB LR13 LR13 LR1 ; SET LR1 CR0 ; DEC LR5 64 ;;
    BLT.S CR0 LR5 full_store ;;
    B last_store ;;
full_store:
    {{ store('L') }}
    INC LR2 1 ; B tile ;;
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
