{# A physical RHS row holds two heads. A shifted cyclic window puts
   either half at either output offset; masks clear the unwanted half. #}
{% macro head(tag, slot, low, high) %}
    SET LR4 {{ cr.sizes }} ;;
{{ tag }}_pair:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR7 LR2 ;;
    LD.MULT R1 LR5 {{ cr.in0 }} ; INC LR5 1 ; SET LR8 CR0 ; SET LR10 LR11 ;;
    LD.MULT.CYCLIC LR7 {{ cr.rhs_start }} {{ slot }} ; DEC LR8 1 ; DEC LR10 1 ; INC LR5 1 ;;
    MULT.RC.VE {{ low }} LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; BEQ LR8 {{ cr.last_k }} {{ tag }}_last ;;
{{ tag }}_next:
    MULT.RC.VE {{ high }} LR10 1 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; ADD LR7 LR7 {{ cr.b_stride }} ; LD.MULT.CYCLIC LR7 {{ cr.rhs_start }} {{ slot }} ;;
    MULT.RC.VE {{ low }} LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; BNE LR8 {{ cr.last_k }} {{ tag }}_next ;;
{{ tag }}_last:
    MULT.RC.VE {{ high }} LR10 1 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; DEC LR4 1 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; BNE LR4 CR0 {{ tag }}_pair ;;
{% endmacro %}

    {# Synthesize two static masks, not a mask from input bits. A zero
       NX8 row decodes as 2^-127; scale it to 1 (byte 00 at scale 127)
       or -31/128 (byte FF). Slots 0/1 keep the low/high 64 lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.width }}.H {{ cr.pair }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.pair }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.width }}.L {{ cr.width }}.H ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.width }}.H {{ cr.pair }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.pair }} ;;
    MULT.VE LR0 {{ cr.normalize_zero }} 0 LR0 {{ cr.width }}.L {{ cr.width }}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.mask_byte }} 0 LR0 {{ cr.width }}.L {{ cr.width }}.H ; ACC.RESHAPE LRD0 LRD2 0 ;;
    MULT.VE LR0 {{ cr.mask_byte }} 0 LR0 {{ cr.width }}.L {{ cr.width }}.H ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD2 24 ;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.width }}.H {{ cr.pair }} LR0 ;;
    LD.MASK LR0 {{ cr.pair }} ; SET LR6 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ; SET LR12 CR0 ;;
    INC LR12 64 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.head_pairs }} ;;
head_pair:
    {{ head('even', 'LR11', 'LR11', 'LR12') }}
    {{ head('odd', 'LR0', 'LR12', 'LR0') }}
    INC LR2 1 ; DEC LR3 1 ;;
    BNE LR3 CR0 head_pair ;;
    ADD LR1 LR1 LR14 ;;
    BNE LR1 LR15 group ;;
    HALT ;;
