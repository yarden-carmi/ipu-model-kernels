{% macro flush(tag) %}
    INC LR2 1 ;;
    BLT.S LR2 LR13 no_flush_{{ tag }} ;;
    ACTIVATE.QUANTIZE identity CR6.L CR9.L CR3 LR9 ;;
    INC LR9 1 ; SET LR2 CR0 ;;
no_flush_{{ tag }}:
{% endmacro %}
    SET LR9 CR0 ; SET LR6 CR0 ; SET LR15 CR0 ;;
    SET LR13 CR0 ; SET LR11 CR0 ;;
    INC LR13 128 ; INC LR11 9 ;;
channel:
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR2 CR0 ; SET LR7 LR6 ;;
    INC LR7 128 ;;
height:
    SET LR4 LR0 ; SET LR3 CR0 ;;
pair:
    LD.MULT R0 LR4 CR2 ;;
    MULT.EE LR6 CR1 0 LR15 CR12.L CR8.L ; AGG.SUM.FIRST LR2 CR12.L ;;
    {{ flush('even') }}
    INC LR4 1 ;;
    LD.MULT R1 LR4 CR2 ;;
    MULT.EE LR6 CR7 0 LR15 CR12.L CR8.L ; AGG.SUM.FIRST LR2 CR12.L ;;
    MULT.EE LR7 CR7 0 LR15 CR12.L CR8.L ; AGG.SUM LR2 CR12.L ;;
    {{ flush('odd') }}
    INC LR3 1 ;;
    BLT.S LR3 CR5 pair ;;
    LD.MULT R0 LR4 CR2 ;;
    MULT.EE LR6 CR1 0 LR15 CR12.L CR8.L ; AGG.SUM.FIRST LR2 CR12.L ;;
    {{ flush('last') }}
    ADD LR0 LR0 CR13 ; INC LR8 1 ; INC LR10 1 ;;
    BLT.S LR8 CR10 not_final ;;
    BLT.S CR0 LR2 final_store ;;
    BEQ CR0 CR0 final_padding ;;
final_store:
    ACTIVATE.QUANTIZE identity CR14.L CR9.L CR3 LR9 ;;
    INC LR9 1 ;;
final_padding:
    SET LR12 CR0 ;;
    BLT.S LR12 CR15 zero_row ;;
    BEQ CR0 CR0 channel_end ;;
zero_row:
    ACTIVATE.QUANTIZE identity CR11.H CR9.L CR3 LR9 ;;
    INC LR9 1 ; INC LR12 1 ;;
    BLT.S LR12 CR15 zero_row ;;
    BEQ CR0 CR0 channel_end ;;
not_final:
    BLT.S LR10 LR11 height ;;
    BLT.S CR0 LR2 group_store ;;
    BEQ CR0 CR0 group_end ;;
group_store:
    ACTIVATE.QUANTIZE identity CR11.L CR9.L CR3 LR9 ;;
    INC LR9 1 ;;
group_end:
    SET LR2 CR0 ; SET LR10 CR0 ;;
    BEQ CR0 CR0 height ;;
channel_end:
    INC LR6 1 ;;
    BLT.S LR6 CR4 channel ;;
    HALT ;;
