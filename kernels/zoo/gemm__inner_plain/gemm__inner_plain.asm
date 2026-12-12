{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ;;
row:
    SET LR7 CR0 ;;
column:
    SET LR8 CR0 ; SET LR9 LR7 ;;
head:
    SET LR10 LR6 ; SET LR11 LR9 ;;
    DEC LR11 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if c == 0 %}.FIRST{% endif %} LR8 {{ cr.full }}.L ; LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ; INC LR10 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L {% if not loop.last %}; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
    INC LR8 1 ; ADD LR9 LR9 {{ cr.weight_stride }} ; BLT.S LR8 {{ cr.heads }} head ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR7 {{ 2 * chunks }} ; BLT.S LR7 {{ cr.columns_end }} column ;;
    ADD LR6 LR6 {{ cr.chunks }} ; BLT.S LR5 {{ cr.output_rows }} row ;;
    HALT ;;
