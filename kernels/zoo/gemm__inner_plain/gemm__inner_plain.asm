{% macro mac(src, first=false) %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.sizes }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro load() %}LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR1 CR0 ;;
    SET LR14 CR0 ; SET LR2 CR1 ;; DEC LR14 1 ;;
row:
    SET LR12 CR0 ; SET LR8 CR1 ;;
head:
    SET LR7 LR12 ; SET LR4 LR1 ;; DEC LR7 1 ; DEC LR4 1 ;;
    SET LR10 CR1 ;
    {{ load() }} ;;
    {{ mac('CR1', true) }} ; {{ load() }} ;;
    {{ mac('CR1') }} ; {{ load() }} ;;
chunk:
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR5 LR14 ; SET LR6 CR0 ;;
lane:
    {{ mac('LR5') }} ; INC LR5 1 ; INC LR6 1 ; INC LR10 1 ; BEQ LR10 {{ cr.k }} finish ;;
    {{ load() }} ; BLT.S LR6 LR15 lane ;;
    B chunk ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.sizes }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; ADD LR12 LR12 {{ cr.tap_rows }} ; INC LR8 1 ; BLT.S LR8 {{ cr.tiles }} head ;;
    ADD LR1 LR1 {{ cr.batch_rows }} ; INC LR2 1 ; BLT.S LR2 {{ cr.batches }} row ;;
    HALT ;;
