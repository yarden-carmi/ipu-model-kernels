{% macro chunk(tag, ds, store_ds, setlim) %}
    SUB LR5 LR0 {{ cr.p24 }} ; SUB LR1 LR8 {{ cr.pk1 }}.L ; SET LR6 {{ setlim }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.pk1 }}.L ; BEQ LR6 CR0 f_{{ tag }} ;;
w_{{ tag }}:
    MULT.RC.VE LR0 {{ cr.c0125 }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.pk1 }}.L ; ADD LR5 LR5 {{ cr.p24 }} ; DEC LR6 1 ; BNE LR6 CR1 w_{{ tag }} ;;
f_{{ tag }}:
    ADD LR5 LR5 {{ cr.p24 }} ; MULT.RC.VE LR0 {{ cr.c0125 }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ;;
    ACTIVATE.QUANTIZE identity {{ store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ; SET LR14 CR0 ;;
d0top:
    SET LR11 CR0 ;;
htop:
    SET LR3 CR0 ; BEQ LR11 {{ cr.pk1 }}.H lasth ;;
    SET LR12 CR0 ;;
    INC LR12 128 ; B lanes ;;
lasth:
    SET LR12 {{ cr.pk4 }}.L ;;
lanes:
    ADD LR8 LR10 LR11 ; SET LR13 CR0 ;;
d1top:
    BEQ {{ cr.pk2 }}.L CR0 skipfull ;;
{{ chunk('full', cr.ds_full, cr.ds_full, cr.pk5 ~ '.H') }}
    ADD LR8 LR8 {{ cr.pk5 }}.L ;;
skipfull:
{{ chunk('tail', cr.ds_tail, cr.ds_tail, cr.pk3 ~ '.H') }}
    ADD LR8 LR8 {{ cr.pk4 }}.H ;;
    INC LR13 1 ; BLT.S LR13 {{ cr.pk3 }}.L d1top ;;
    ADD LR3 LR3 {{ cr.p24 }} ; DEC LR12 1 ; BNE LR12 CR1 lanes ;;
    INC LR11 1 ; BLT.S LR11 {{ cr.pk1 }}.H htop ;;
    ADD LR10 LR10 {{ cr.d0step }} ;;
    INC LR14 1 ; BLT.S LR14 {{ cr.pk2 }}.H d0top ;;
    HALT ;;
