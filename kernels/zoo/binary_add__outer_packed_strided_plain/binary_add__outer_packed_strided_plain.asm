    SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
outer:
    SET LR3 LR5 ; SET LR4 LR6 ; SET LR8 CR0 ;;
row:
    SET LR2 CR0 ;;
element:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.eleven }} ;;
    BLT.S LR4 {{ cr.carrythreshold }} nocarry ; ADD LR4 LR4 {{ cr.ninetytwo }} ; INC LR2 1 ;;
    SUB LR4 LR4 {{ cr.hundredtwentyeight }} ; INC LR3 1 ;;
nocarry:
    BLT.S LR2 {{ cr.hundredtwentyeight }} element ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    BLT.S LR8 {{ cr.three }} row ; INC LR1 1 ;;
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 {{ cr.hundredtwentyeight }} baseok ;;
    SET LR6 CR0 ; INC LR5 1 ;;
baseok:
    BLT.S LR7 {{ cr.fifteenhundred }} outer ;;
    HALT ;;
