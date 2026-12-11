{# Query features are scalar lanes and key tokens are contiguous lanes.
   The stream keeps the next key row one load ahead, so each reduction
   iteration is one word without a packed-key copy. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro key() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR4 1 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
tile:
    SET LR15 LR2 ; ADD LR9 LR3 LR10 ; ADD LR11 LR2 {{ cr.k }} ;;
    BGT.S LR11 {{ cr.limits }}.L split_tile ;;
    BLE.S {{ cr.k }} {{ cr.limits }}.H split_tile ; DEC LR11 3 ; {{ key() }} ;;
    {{ mac(true) }} {{ key() }} ADD LR9 LR9 {{ cr.tiles }} ;;
stream:
    {{ mac() }} {{ key() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; BLT.S LR15 LR11 stream ;;
    {{ mac() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; B store_tile ;;
split_tile:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR11 LR7 ;;
    SET LR12 {{ cr.k }} ;;
    {{ key() }} ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; B advance ;;
generic:
    {{ key() }} ;;
    {{ mac() }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
advance:
    BEQ LR12 CR0 store_tile ; INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 generic ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; B generic ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    {{ store('H') }} ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.m }} row ;;
    INC LR5 1 ; INC LR6 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SUB LR3 LR9 LR10 ; ADD LR2 LR2 {{ cr.k }} ;;
    INC LR3 1 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
normalize:
    BLT.S LR2 LR11 normalized ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B normalize ;;
normalized:
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; B head ;;
full:
    {{ store('L') }} B tile ;;
done:
    HALT ;;
