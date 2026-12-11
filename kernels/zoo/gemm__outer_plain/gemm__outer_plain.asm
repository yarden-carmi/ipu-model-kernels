{% macro dot_chunk(more) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L{% if more %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR5 1 ;;
    DEC LR12 1 ;;
batch:
    SET LR10 CR0 ; SET LR13 CR0 ; SET LR14 {{ cr.bias_rows }} ;;
    DEC LR13 1 ; DEC LR14 1 ;;
channel:
    SET LR3 LR12 ; SET LR7 {{ cr.spatial }} ;;
group:
    SET LR1 CR0 ; SET LR9 LR13 ;;
pixel_loop:
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ; SET LR2 LR3 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.one }}.L ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR4 LR14 ;;
{% for chunk in range((k + 127) // 128) %}
    {{ dot_chunk(chunk + 1 < (k + 127) // 128) }}
{% endfor %}
    ADD LR3 LR3 {{ cr.chunks }} ; INC LR1 1 ; DEC LR7 1 ;;
    SET LR9 LR13 ;;
    BEQ LR7 CR0 last_group ;;
    BLT.S LR1 LR6 pixel_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B group ;;
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    INC LR10 1 ; INC LR13 2 ; ADD LR14 LR14 {{ cr.weight_step }} ;;
    BLT.S LR10 LR15 channel ;;
    ADD LR12 LR12 {{ cr.batch_step }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
