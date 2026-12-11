{% macro pair() %}
    MULT.EE LR2 CR1 0 LR4 CR12.L CR8.L ; AGG.SUM.FIRST LR3 CR12.L ;;
    INC LR3 1 ;;
    MULT.EE LR2 CR7 0 LR4 CR12.L CR8.L ; AGG.SUM.FIRST LR3 CR12.L ;;
    INC LR2 1 ;;
    MULT.EE LR2 CR7 0 LR4 CR12.L CR8.L ; AGG.SUM LR3 CR12.L ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
plane:
    SET LR7 CR0 ;;
rows:
    SET LR2 CR0 ; SET LR3 CR0 ;;
    LD.MULT R0 LR0 CR2 ;;
    INC LR0 1 ; INC LR7 1 ;;
    SET LR4 CR0 ;;
first:
    {{ pair() }}
    BLT.S LR2 CR5 first ;;
    MULT.EE LR2 CR1 0 LR4 CR12.L CR8.L ; AGG.SUM.FIRST LR3 CR12.L ;;
    INC LR3 1 ;;
    BLT.S LR7 CR10 second ;;
    ACTIVATE.QUANTIZE identity CR11.L CR9.L CR3 LR1 ;;
    INC LR1 1 ;;
    B next_plane ;;
second:
    LD.MULT R0 LR0 CR2 ;;
    INC LR0 1 ; INC LR7 1 ; SET LR2 CR0 ;;
second_loop:
    {{ pair() }}
    BLT.S LR2 CR5 second_loop ;;
    MULT.EE LR2 CR1 0 LR4 CR12.L CR8.L ; AGG.SUM.FIRST LR3 CR12.L ;;
    ACTIVATE.QUANTIZE identity CR6.L CR9.L CR3 LR1 ;;
    INC LR1 1 ;;
    BLT.S LR7 CR10 rows ;;
next_plane:
    INC LR6 1 ;;
    BLT.S LR6 CR4 plane ;;
    HALT ;;
