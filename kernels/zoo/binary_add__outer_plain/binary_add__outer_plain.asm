{# Gather each transposed input element directly into its output lane. #}
{% macro store(mask) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; SET LR13 CR0 ; SET LR11 CR0 ;;
    INC LR13 128 ; DEC LR11 1 ; SET LR12 CR0 ;;
    INC LR12 127 ;;
batch:
    SET LR4 LR3 ; SET LR5 CR0 ; SET LR7 CR0 ;;
item:
    SET LR8 LR4 ; SET LR9 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
element:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; ADD LR8 LR8 {{ cr.input_step }} ; INC LR9 1 ; INC LR2 1 ;;
    BLT.S LR2 LR12 not_full ;;
    {{ store('CR15.L') }}
not_full:
    BLT.S LR9 {{ cr.width }} element ;;
    BEQ LR2 LR11 item_end ;;
    {{ store(cr.tail ~ '.L') }}
item_end:
    INC LR5 1 ; INC LR7 1 ;;
    BLT.S LR5 {{ cr.items }} more_items ;;
    ADD LR3 LR3 {{ cr.input_batch }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.batches }} batch ;;
    HALT ;;
more_items:
    BLT.S LR7 LR13 item ;;
    SET LR7 CR0 ; INC LR4 1 ; B item ;;
