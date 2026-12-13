{# Spatial lanes are kept in the producer's packed channel planes. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR12 {{ cr.batches }} ; SET LR1 CR0 ;;
    INC LR1 128 ;;
batch:
    SET LR9 CR0 ; SET LR13 {{ cr.n }} ;;
channel:
    SET LR10 LR8 ; SET LR14 {{ cr.pitch }} ;;
spatial:
    SET LR6 LR10 ; SET LR7 LR9 ; SET LR4 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ;;
tap:
    LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.RC.VE LR1 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
{% if k > 32 %}
    MULT.RC.VE LR1 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
{% endif %}
    MULT.RC.VE LR1 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; ADD LR6 LR6 {{ cr.pitch }} ; DEC LR4 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ; BNE LR4 CR1 tap ;;
{% if out0_d3 % (128 // out0_d2 if out0_d2 <= 128 else 1) %}
    BEQ LR14 CR1 odd_store ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% if out0_d3 % (128 // out0_d2 if out0_d2 <= 128 else 1) %}
    B store_done ;;
odd_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.odd_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
store_done:
{% endif %}
    INC LR5 1 ; INC LR10 1 ; DEC LR14 1 ; BNE LR14 CR1 spatial ;;
    ADD LR9 LR9 {{ cr.weight_stride }} ; DEC LR13 1 ; BNE LR13 CR1 channel ;;
    ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
