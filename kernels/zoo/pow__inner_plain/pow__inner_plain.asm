{% macro square(ds) %}
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0;;
MULT.RC.VS LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1;;
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0;;
row_loop:
SET LR3 {{ cr.chunks }};;
DEC LR3 1;;
BEQ LR3 CR0 tail_chunk;;
chunk_loop:
{{ square(cr.full) }}
INC LR1 1 ; DEC LR3 1;;
BNE LR3 CR0 chunk_loop;;
tail_chunk:
{{ square(cr.tail) }}
INC LR1 1 ; INC LR2 1;;
BLT.S LR2 {{ cr.in0_d0 }} row_loop;;
HALT;;
