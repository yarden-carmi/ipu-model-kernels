{% macro reduce(tag, mask, first) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR9 LR2 ; SET LR8 CR0 ;;
    ADD LR1 LR1 {{ cr.astride }} ; DEC LR8 1 ;;
    BEQ {{ cr.astride }} CR1 {{ tag }}_loaded ;;
    DEC LR1 1 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ;;
{{ tag }}_loaded:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; SET LR10 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR7 ;;
    MULT.RC.VE LR13 LR8 {{ mask }} LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; ADD LR9 LR9 {{ cr.bstride }} ; INC LR8 1 ; DEC LR10 1 ;;
{{ tag }}_loop:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR7 ;;
    MULT.RC.VE LR13 LR8 {{ mask }} LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstride }} ; INC LR8 1 ; DEC LR10 1 ; BLT.S CR1 LR10 {{ tag }}_loop ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.normalize_zero }} 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.mask_byte }} 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.RESHAPE LRD0 LRD2 0 ;;
    MULT.VE LR0 {{ cr.mask_byte }} 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD2 24 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR0 ;;
    LD.MASK LR0 {{ cr.tmp }} ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR3 {{ cr.m }} ; SET LR7 CR0 ;;
    INC LR7 128 ;;
row:
    BNE LR11 CR0 high ;;
    SET LR13 LR12 ;;
    {{ reduce('low', 0, true) }}
    INC LR11 1 ; B next ;;
high:
    SET LR13 CR0 ;;
    INC LR13 64 ;;
    SUB LR13 LR13 LR12 ;;
    {{ reduce('high', 1, false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR11 CR0 ;;
    INC LR4 1 ;;
next:
    BNE LR3 CR1 not_last ;;
    BEQ LR11 CR0 not_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR11 CR0 ;;
    INC LR4 1 ;;
not_last:
    DEC LR3 1 ; BNE LR3 CR1 row ;;
    DEC LR14 1 ; BEQ LR14 CR1 done ;;
    SET LR3 {{ cr.m }} ; BEQ LR12 CR0 odd ;;
    SET LR12 CR0 ; INC LR2 1 ; B row ;;
odd:
    INC LR12 64 ; B row ;;
done:
    HALT ;;
