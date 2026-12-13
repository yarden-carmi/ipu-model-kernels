{# Fixed layouts: one K-vector per RHS row and one output row per column
   for m=1. Reduce and store in the same word. #}
{% macro dot(lane, first) -%}
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} {{ lane }} {{ cr.dotwidth }}.L
{%- endmacro %}
{% macro fast_store() -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR12 CR0 ;;
    BNE {{ cr.m }} CR1 group ;;
    BNE {{ cr.kchunks }} CR1 group ;;
    DEC LR2 1 ;;
fast_group:
    SET LR5 LR1 ; ADD LR4 LR1 {{ cr.n }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR4 2 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR12 ; BEQ {{ cr.n }} CR1 fast_last ;;
    {# Keep A resident in R0 and replace the consumed RHS row in place.
       The short branch sees LR5 before INC; the load sees it after INC. #}
fast_column:
    {{ dot('LR12', true) }} ; {{ fast_store() }} ; INC LR2 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR12 ; BLT.S LR5 LR4 fast_column ;;
fast_last:
    {{ dot('LR12', true) }} ; {{ fast_store() }} ; INC LR2 1 ; INC LR0 1 ; ADD LR1 LR1 {{ cr.bbatch }} ;;
    BNE LR3 CR1 fast_group ; DEC LR3 1 ;;
    HALT ;;
group:
    SET LR4 {{ cr.n }} ; SET LR5 LR1 ;;
column:
    SET LR6 LR0 ; SET LR7 {{ cr.m }} ;;
tile:
    SET LR8 CR0 ;;
row:
    SET LR9 LR6 ; SET LR10 LR5 ; SET LR11 {{ cr.kchunks }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; BEQ LR11 CR1 single_chunk ;;
    {{ dot('LR8', true) }} ; INC LR9 1 ; DEC LR11 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{ cr.in1 }} ; BEQ LR11 CR1 last_chunk ;;
more:
    {{ dot('LR8', false) }} ; INC LR9 1 ; DEC LR11 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{ cr.in1 }} ; BNE LR11 CR1 more ;;
last_chunk:
    {{ dot('LR8', false) }} ; B row_done ;;
single_chunk:
    {{ dot('LR8', true) }} ;;
row_done:
    ADD LR6 LR6 {{ cr.kchunks }} ; INC LR8 1 ; DEC LR7 1 ; BEQ LR7 CR1 store ;;
    BLT.S LR8 {{ cr.lanes }} row ;;
store:
    BEQ LR7 CR0 last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ;;
    BNE LR7 CR0 tile ;;
    ADD LR5 LR5 {{ cr.kchunks }} ; DEC LR4 1 ; BNE LR4 CR1 column ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
