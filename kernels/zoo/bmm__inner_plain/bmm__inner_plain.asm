    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.groups }} ; SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
{# The load sees the updated RHS address; the multiply sees the previous row.
   Scalar selection sees the updated lane, while the branch sees the old lane. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR2 1 ; ADD LR4 LR4 {{ cr.nblocks }} ;
{%- endmacro %}
batch:
    SET LR9 {{ cr.m }} ;;
row:
    SET LR5 {{ cr.nblocks }} ; SET LR6 LR7 ;;
block:
    SET LR3 LR1 ; SET LR4 LR6 ; SET LR11 {{ cr.k }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    SET LR2 CR0 ; SET LR14 LR11 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BLE.S LR11 LR12 first_bound ;;
    SET LR14 LR12 ;;
first_bound:
    SUB LR11 LR11 LR14 ; DEC LR14 2 ; DEC LR2 1 ;;
    {{ mac(true) }} BEQ LR2 LR14 chunk_done ;;
prime:
    SET LR15 LR14 ;;
    DEC LR15 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BEQ LR2 LR14 last ;;
loop:
    {{ mac() }} LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BLT.S LR2 LR15 loop ;;
last:
    {{ mac() }} ;;
chunk_done:
    BEQ LR11 CR0 finish ;;
    SET LR2 CR0 ; INC LR3 1 ; SET LR14 LR11 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLE.S LR11 LR12 bound ;;
    SET LR14 LR12 ;;
bound:
    SUB LR11 LR11 LR14 ; DEC LR14 2 ; DEC LR2 1 ; B prime ;;
finish:
    BEQ LR5 CR1 tail ;;
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;
{%- endmacro %}
    {{ store(cr.full) }} INC LR6 1 ; DEC LR5 1 ;;
    INC LR10 1 ; B block ;;
tail:
    {{ store(cr.tails) }} ;;
    INC LR10 1 ; ADD LR1 LR1 {{ cr.achunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
