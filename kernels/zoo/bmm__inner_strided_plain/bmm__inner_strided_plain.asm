{% macro head(rc, tag) %}
    SET LR6 CR0 ;;
tile_{{ tag }}:
    LD.MULT R0 LR7 {{ cr.in1 }} ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
col_{{ tag }}:
    MULT.RC.VV {{ rc }} R0 0 LR14 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.L ; INC LR8 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; BLT.S LR8 LR13 col_{{ tag }} ;;
    MULT.RC.VV {{ rc }} R0 0 LR14 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.L ; INC LR8 1 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    BEQ LR6 {{ cr.lasttile }} end_{{ tag }} ;;
    INC LR3 1 ; INC LR6 1 ; B tile_{{ tag }} ;;
end_{{ tag }}:
    INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
    SET LR14 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 112 ; INC LR10 112 ; SET LR12 CR11 ;;
    INC LR9 112 ; INC LR10 112 ; SET LR13 CR0 ;;
    INC LR9 48 ; INC LR10 112 ; INC LR13 125 ;;
    INC LR9 112 ; INC LR10 112 ;;
pair:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ;;
{{ head('LR14', 'e') }}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR9 ;;
{{ head('LR10', 'o') }}
    INC LR0 1 ;;
    DEC LR12 2 ;;
    BNZ LR12 pair ;;
    HALT ;;
