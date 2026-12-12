    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR3 CR0 ;;
    SET LR14 CR0 ; INC LR3 127 ;;
batch:
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
pair:
    SET LR4 CR0 ; SET LR15 CR0 ;;
column:
    ADD LR5 LR10 LR11 ; SET LR6 CR0 ;;
element:
    {# The required layouts transpose the lane axis; gather each source element. #}
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.EE LR12 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.EE LR12 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.source_stride }} ;;
    INC LR4 1 ; BLT.S LR4 LR3 continue_element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR4 CR0 ;;
    INC LR1 1 ;;
continue_element:
    BLT.S LR6 {{ cr.source_width }} element ;;
    INC LR13 1 ; INC LR12 1 ;;
    BLT.S LR12 LR2 no_wrap ;;
    SET LR12 CR0 ; INC LR11 1 ;;
no_wrap:
    BEQ LR13 {{ cr.source_depth }} last_column ;;
    INC LR15 1 ; BLT.S LR15 CR1 column ;;
    BEQ LR4 CR0 pair ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B pair ;;
last_column:
    BEQ LR4 CR0 next_batch ;;
{% if out0_d2 % 2 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.odd_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
    INC LR1 1 ;;
next_batch:
    ADD LR10 LR10 {{ cr.plane_rows }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.output_counts }} batch ;;
    HALT ;;
