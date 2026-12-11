    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 125 ;;
{% if out0_d1 > 128 %}
    SET LR12 CR0 ;;
    INC LR12 127 ;;
{% endif %}
outer:
    SET LR4 CR0 ; SET LR5 CR0 ;;
rows:
    SET LR6 CR0 ; SET LR7 LR2 ;;
chunks:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR8 CR0 ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
    DEC LR8 1 ;;
columns:
    MULT.EE LR5 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; LD.MULT R0 LR7 {{ cr.in1 }} ; ADD LR7 LR7 {{ cr.groups }} ; INC LR8 1 ; BLT.S LR8 LR10 columns ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; INC LR8 1 ; ADD LR7 LR7 {{ cr.groups }} ;;
    SET LR11 LR1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.chunks }} chunks ;;
{% if out0_d1 > 128 %}
    INC LR5 1 ; BLT.S LR5 LR12 rows_check ;;
    SET LR5 CR0 ; INC LR2 1 ;;
rows_check:
    INC LR4 1 ; BLT.S LR4 {{ cr.d1 }} rows ;;
{% else %}
    INC LR4 1 ; INC LR5 1 ; BLT.S LR4 {{ cr.d1 }} rows ;;
{% endif %}
    ADD LR3 LR3 {{ cr.plane }} ; SET LR2 LR3 ; INC LR9 1 ; BLT.S LR9 {{ cr.d0 }} outer ;;
    HALT ;;
