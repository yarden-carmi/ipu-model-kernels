{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro next_rhs() -%}
    ADD LR4 LR4 {{ cr.nblocks }} ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;
{%- endmacro %}

{# Work within one A row. Pipeline each RHS load one product ahead,
   peeling the final product so the stream never reads beyond K. #}
{% macro chunk(tag, first) %}
{{ tag }}:
    SET LR13 LR15 ; SET LR2 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR11 LR15 {{ tag }}_short ;;
    B {{ tag }}_start ;;
{{ tag }}_short:
    SET LR13 LR11 ;;
{{ tag }}_start:
    SET LR12 LR13 ; SUB LR11 LR11 LR13 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    DEC LR12 3 ; BEQ LR13 CR1 {{ tag }}_single ;;
    {{ mac(first) }} {{ next_rhs() }} BLT.S LR12 CR0 {{ tag }}_last ;;
{{ tag }}_stream:
    {{ mac() }} INC LR2 1 ; {{ next_rhs() }} BLT.S LR2 LR12 {{ tag }}_stream ;;
{{ tag }}_last:
    {{ mac() }} INC LR2 1 ; B chunk_done ;;
{{ tag }}_single:
    {{ mac(first) }} B finish ;;
{% endmacro %}

{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.groups }} ; SET LR10 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR9 {{ cr.m }} ;;
row:
    SET LR5 {{ cr.nblocks }} ; SET LR6 LR7 ;;
block:
    SET LR3 LR1 ; SET LR4 LR6 ; SET LR11 {{ cr.k }} ;;
    {{ chunk('first_chunk', true) }}
    {{ chunk('next_chunk', false) }}
chunk_done:
    INC LR3 1 ; ADD LR4 LR4 {{ cr.nblocks }} ; BNE LR11 CR0 next_chunk ;;
finish:
    BEQ LR5 CR1 tail ;;
    {{ store(cr.full ~ '.L') }} INC LR6 1 ; DEC LR5 1 ;;
    INC LR10 1 ; B block ;;
tail:
    {{ store(cr.tails ~ '.L') }} ;;
    INC LR10 1 ;;
    ADD LR1 LR1 {{ cr.achunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
