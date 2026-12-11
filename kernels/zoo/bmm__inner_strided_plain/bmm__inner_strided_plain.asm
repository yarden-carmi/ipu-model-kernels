{# Transpose the key view into feature-major rows. #}
    SET LR0 CR0 ; SET LR1 {{ cr.keyrow }}.L ; SET LR2 {{ cr.keylane }} ;;
    SET LR3 CR0 ; SET LR11 CR0 ; SET LR6 LR5 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;; INC LR12 128 ; INC LR13 127 ;;
pack_plane:
    SET LR5 LR6 ;;
pack_feature:
    SET LR10 LR1 ; SET LR15 LR4 ; SET LR14 CR0 ;; DEC LR14 1 ;;
pack_token:
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR14 1 ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.bstride_ds }}.H ; ADD LR10 LR10 {{ cr.arows }} ; DEC LR15 1 ; BEQ LR15 CR1 pack_store ;;
    BLT.S LR14 LR13 pack_token ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.keys }} LR3 ;;
    INC LR3 1 ; SET LR14 CR0 ;;
    DEC LR14 1 ; B pack_token ;;
pack_store:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.keys }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ; DEC LR5 1 ;;
    BLT.S LR2 LR12 pack_feature_check ;;
    SET LR2 CR0 ; INC LR1 1 ;;
pack_feature_check:
    BNE LR5 CR0 pack_feature ;;
    {# Advance to the next input plane's key offset. #}
    SET LR2 {{ cr.keylane }} ; ADD LR11 LR11 {{ cr.keyrow }}.H ;;
    ADD LR1 LR11 {{ cr.keyrow }}.L ;;
    DEC LR7 1 ;;
    BEQ LR7 CR0 pack_done ;;
    B pack_plane ;;
pack_done:
    SET LR11 CR0 ;;

{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro key() -%}
    LD.MULT.CYCLIC LR13 {{ cr.keys }} LR0 ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{%- endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR10 {{ cr.out0_d1 }} ;;
head:
    SET LR5 LR1 ; SET LR6 CR0 ;;
row:
    SET LR7 CR0 ;;
tile:
    ADD LR13 LR3 LR7 ; SET LR14 LR2 ; ADD LR15 LR2 LR8 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR15 1 ; {{ key() }} ;;
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    BLT.S LR14 LR15 cross_first ;;
    SET LR14 LR2 ;;
    BEQ LR14 LR15 single ;;
    {{ mac(true) }} ADD LR13 LR13 {{ cr.bstride_ds }}.L ; {{ key() }} DEC LR15 1 ;;
    BEQ LR14 LR15 last ; DEC LR15 1 ;;
reduce:
    {{ mac() }} ADD LR13 LR13 {{ cr.bstride_ds }}.L ; {{ key() }} INC LR14 1 ; BLT.S LR14 LR15 reduce ;;
last:
    {{ mac() }} INC LR14 1 ; B store_tile ;;
single:
    {{ mac(true) }} B store_tile ;;

cross_first:
    SET LR14 LR2 ; SET LR15 LR8 ;;
    {{ mac(true) }} DEC LR15 1 ; B cross_advance ;;
cross_reduce:
    {{ mac() }} DEC LR15 1 ;;
    BEQ LR15 CR0 restore_setup ;;
cross_advance:
    ADD LR13 LR13 {{ cr.bstride_ds }}.L ; {{ key() }} INC.MODP2 LR14 CR1 7 ;;
    BNE LR14 CR0 cross_reduce ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; B cross_reduce ;;
restore_setup:
    ADD LR15 LR2 LR8 ; SET LR14 CR0 ;;
    DEC LR15 1 ; INC LR14 128 ;;
restore:
    DEC LR5 1 ; DEC LR15 128 ;;
    BGE.S LR15 LR14 restore ;;

store_tile:
    INC LR7 1 ;;
    BLT.S LR7 LR9 full ;;
    {{ store('H') }} ;;
    INC LR4 1 ; ADD LR5 LR5 {{ cr.arows }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.m }} row ;;
    INC LR12 1 ;;
    BEQ LR12 {{ cr.b }} done ;;
    ADD LR13 LR13 {{ cr.bstride_ds }}.L ; DEC LR7 1 ; ADD LR2 LR2 LR8 ;;
    SUB LR3 LR13 LR7 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
normalize:
    BLT.S LR2 LR15 next_head ;;
    DEC LR2 128 ; INC LR1 1 ; B normalize ;;
next_head:
    BLT.S LR12 LR10 head ;;
    ADD LR10 LR10 {{ cr.out0_d1 }} ; ADD LR1 LR1 {{ cr.astep }} ; ADD LR3 LR3 LR11 ;;
    SET LR2 CR0 ; B head ;;
full:
    {{ store('L') }} ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
