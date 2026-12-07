{# Dot products in stored order: each input column is a row, and the
   folded weights select the stored lanes belonging to one viewed row. #}
    SET LR0 CR0 ; SET LR1 {{ cr.batches }} ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
batch:
    SET LR3 {{ cr.nm1 }} ; SET LR4 CR1 ;;
channel:
    SET LR5 {{ cr.qm1 }} ; SET LR6 LR4 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
group:
    SET LR7 {{ cr.km1 }} ; ADD LR8 LR2 LR9 ;;
column:
    SET LR12 LR6 ; LD.MULT R0 LR6 {{ cr.w }} ;;
{% for i in range(4) %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; INC LR8 1 ; INC LR12 1{% if i == 0 %} ; INC LR11 1{% endif %} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if i == 0 else '' }} LR11 {{ cr.full }}.L ; LD.MULT R0 LR12 {{ cr.w }} ;;
{% endfor %}
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; BNE LR11 {{ cr.lastlane }} next_column ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
next_column:
    DEC LR7 1 ; BNE LR7 CR0 column ;;
    INC LR6 5 ; DEC LR5 1 ; BNE LR5 CR0 group ;;
    SET LR4 LR6 ; DEC LR3 1 ; BNE LR3 CR0 channel ;;
    ADD LR2 LR2 {{ cr.batchstride }} ; DEC LR1 1 ; BNE LR1 CR0 batch ;;
    HALT ;;
