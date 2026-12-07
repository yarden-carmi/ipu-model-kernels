{% macro head(tag, offset) %}
    SET LR2 CR0 ; SET LR4 {{ cr.rows }} ;;
    INC LR2 {{ offset }} ;;
{{ tag }}_row:
    SET LR5 LR1 ; SET LR6 LR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; DEC LR5 1 ;;
    INC LR9 125 ; SUB LR6 LR6 {{ cr.stride }} ; DEC LR8 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR7 ; ADD LR6 LR6 {{ cr.stride }} ;;
    MULT.RC.VE LR2 LR8 0 LR7 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR7 ; ADD LR6 LR6 {{ cr.stride }} ; INC LR8 1 ;;
{{ tag }}_first:
    MULT.RC.VE LR2 LR8 0 LR7 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR7 ; ADD LR6 LR6 {{ cr.stride }} ; INC LR8 1 ; BLT.S LR8 LR9 {{ tag }}_first ;;
    MULT.RC.VE LR2 LR8 0 LR7 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR7 ; ADD LR6 LR6 {{ cr.stride }} ; INC LR8 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
{{ tag }}_second:
    MULT.RC.VE LR2 LR8 0 LR7 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR7 ; ADD LR6 LR6 {{ cr.stride }} ; INC LR8 1 ; BLT.S LR8 LR9 {{ tag }}_second ;;
    MULT.RC.VE LR2 LR8 0 LR7 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR1 LR1 {{ cr.chunks }} ; DEC LR4 1 ; BNE LR4 CR1 {{ tag }}_row ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
pair:
    {{ head('even', 0) }}
    {{ head('odd', 64) }}
    INC LR0 1 ; DEC LR11 1 ; BNE LR11 CR1 pair ;;
    HALT ;;
