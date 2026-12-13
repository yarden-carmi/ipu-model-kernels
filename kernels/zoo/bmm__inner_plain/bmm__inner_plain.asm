    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.groups }} ; SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    BNE {{ cr.full }}.H CR0 aligned_init ;;
batch:
    SET LR9 {{ cr.m }} ;;
row:
    SET LR5 {{ cr.nblocks }} ; SET LR6 LR7 ;;
block:
    SET LR3 LR1 ; SET LR4 LR6 ; SET LR11 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{# The fixed RHS layout supplies one K slice per load (even for short N).
   Issue the next slice in the current MAC word, without staging or repacking. #}
chunk:
    SET LR2 CR0 ; SET LR13 LR12 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR12 LR11 chunk_count ;;
    SET LR13 LR11 ;;
chunk_count:
    SUB LR11 LR11 LR13 ; DEC LR13 1 ; DEC LR2 1 ;;
    BEQ LR13 CR0 last ;;
{% macro mac() -%}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; ADD LR4 LR4 {{ cr.nblocks }}
{%- endmacro %}
loop:
    {{ mac() }} ; DEC LR13 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BNE LR13 CR1 loop ;;
last:
    {{ mac() }} ; INC LR3 1 ; BEQ LR11 CR0 finish ;;
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; B chunk ;;
finish:
    BEQ LR5 CR1 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR6 1 ; INC LR10 1 ; DEC LR5 1 ; B block ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR6 1 ; DEC LR5 1 ;;
    INC LR10 1 ; BNE LR5 CR0 block ;;
    ADD LR1 LR1 {{ cr.achunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;

{# For complete A rows and a single output tile, overlap the next A load
   with the last product of this chunk. The RHS is already one word ahead. #}
{% macro aligned_mac(first=false) -%}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR2 1
{%- endmacro %}
aligned_init:
    DEC LR15 1 ; INC LR14 124 ; DEC LR10 1 ;;
aligned_batch:
    SET LR9 {{ cr.m }} ; ADD LR13 LR12 LR15 ;;
aligned_row:
    SET LR4 LR7 ; SET LR11 {{ cr.achunks }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SET LR2 LR15 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    {{ aligned_mac(true) }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
aligned_stream:
    {{ aligned_mac() }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BLT.S LR2 LR14 aligned_stream ;;
    {{ aligned_mac() }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BEQ LR11 CR1 aligned_store ;;
    {{ aligned_mac() }} ; INC LR1 1 ; DEC LR11 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SET LR2 LR15 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; B aligned_stream ;;
aligned_store:
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; DEC LR9 1 ; INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; BNE LR9 CR1 aligned_row ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 aligned_batch ;;
    HALT ;;
