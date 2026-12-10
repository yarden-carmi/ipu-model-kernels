{# Each output lane is a spatial position; reduce the input-channel row
   directly into that lane. Two weight planes preserve coefficient precision. #}
{% macro dot(first=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.full }}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ; SET LR14 LR2 ;;
batch:
    SET LR5 CR0 ; SET LR15 LR11 ;;
channel:
    SET LR3 LR4 ; SET LR13 {{ cr.out_rows }} ;;
out_row:
    SET LR7 CR0 ; SET LR12 {{ cr.row_width }} ;;
    DEC LR7 1 ;;
{% if out0_d2 % ( [out0_d2, 128 // out0_d3] | min ) != 0 %}
    BNE LR13 CR1 pixels ;;
    SET LR12 {{ cr.last_width }} ;;
{% endif %}
pixels:
    SET LR9 LR5 ; SET LR10 LR3 ; SET LR8 {{ cr.chunks }} ;;
    DEC LR9 1 ; DEC LR10 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
chunks:
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ;;
    {{ dot() }}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; DEC LR8 1 ; BNE LR8 CR1 chunks ;;
    ADD LR3 LR10 CR1 ; DEC LR12 1 ; BNE LR12 CR1 pixels ;;
{% if out0_d2 % ( [out0_d2, 128 // out0_d3] | min ) != 0 %}
    BEQ LR13 CR1 last_row ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; DEC LR13 1 ; BNE LR13 CR1 out_row ;;
    B channel_end ;;
{% if out0_d2 % ( [out0_d2, 128 // out0_d3] | min ) != 0 %}
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endif %}
channel_end:
    ADD LR5 LR5 LR1 ; DEC LR15 1 ; BNE LR15 CR1 channel ;;
    ADD LR4 LR4 {{ cr.batch_pitch }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
