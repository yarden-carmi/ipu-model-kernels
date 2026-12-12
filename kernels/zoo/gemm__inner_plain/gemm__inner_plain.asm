{# Keep the panel accumulator, but walk K-lane dots down each output row. #}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set blocks = (in0_d2 + 127) // 128 %}
{% macro store(ds) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1
{%- endmacro %}
{% macro product() -%}
MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR8 {{ f }} ; INC LR8 1
{%- endmacro %}
{% macro stream() %}
1:
    {{ product() }} ; ADD LR10 LR10 {{ cr.chunks }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; BLT.S LR8 LR11 1b ;;
2:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR15 {{ cr.batches }} ; DEC LR1 1 ;;
batch:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR14 CR0 ;;
    DEC LR14 1 ;;
panel:
    SET LR6 {{ cr.msize }} ;;
row:
    LD.MULT R0 LR14 {{ cr.b }} ; INC LR14 1 ; SET LR5 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
segment:
    ADD LR9 LR5 LR6 ; SET LR12 LR3 ; SET LR13 LR4 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR9 LR11 segment_ready ;;
    SET LR9 LR11 ;;
segment_ready:
    SUB LR11 LR9 LR5 ; SET LR7 {{ cr.chunks }} ;;
    SUB LR6 LR6 LR11 ; SET LR11 LR9 ;;
    DEC LR11 3 ;;
{% if blocks <= 32 %}
    LD.MULT R0 LR13 {{ cr.w }} ; SUB LR7 LR5 CR1 ;;
{% for block in range(blocks) %}
    SET LR10 LR12 ; SET LR8 LR7 ; INC LR12 1 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; BLT.S LR11 LR7 2f ;;
    {{ stream() }}
    {{ product() }} ; INC LR13 1{% if not loop.last %} ; LD.MULT R0 LR13 {{ cr.w }}{% endif %} ;;
{% endfor %}
{% else %}
dot:
    LD.MULT R0 LR13 {{ cr.w }} ; SET LR10 LR12 ; SUB LR8 LR5 CR1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR13 1 ; INC LR12 1 ; BLT.S LR11 LR8 2f ;;
    {{ stream() }}
    {{ product() }} ; DEC LR7 1 ; BLT.S CR1 LR7 dot ;;
{% endif %}
    SET LR5 LR9 ; ADD LR3 LR10 CR1 ; BNE LR6 CR0 full_row ;;
    INC LR2 1 ; SET LR4 LR13 ;;
    BEQ LR2 {{ cr.channels }} batch_end ;;
    SUB LR3 LR3 {{ cr.batchstep }} ; SET LR6 {{ cr.msize }} ; SET LR7 LR2 ;;
    INC.MODP2 LR7 CR0 1 ;;
    BEQ LR7 CR0 panel_end ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    BLT.S LR5 LR7 segment ;;
full_row:
    {{ store(cr.full) }} ; B row ;;
panel_end:
    {{ store(cr.tail) }} ; B panel ;;
batch_end:
    {{ store(cr.last_tail) }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
