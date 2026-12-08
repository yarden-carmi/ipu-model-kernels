{# Scalar gather fallback, operating directly on the handed rows. #}
{% set tiles = (in0_d3 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
pixel:
    SET LR7 LR2 ; SET LR8 LR2 ; SET LR10 LR5 ;;
    INC LR8 {{ k }} ; INC LR10 {{ k }} ; SET LR14 CR0 ;;
    BGE.S LR7 LR0 y_start_ok ;;
    SET LR7 CR0 ;;
y_start_ok:
    BGE.S {{ cr.height }} LR8 y_end_ok ;;
    SET LR8 {{ cr.height }} ;;
y_end_ok:
    BGE.S {{ cr.width }} LR10 x_end_ok ;;
    SET LR10 {{ cr.width }} ;;
x_end_ok:
    ADD LR11 LR1 LR7 ;;
    {% if tiles == 2 %}ADD LR11 LR11 LR7 ;;{% endif %}
tap_row:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {% if tiles == 2 %}INC LR11 1 ;; LD.MULT R1 LR11 {{ cr.in0 }} ;;{% endif %}
    SET LR9 LR5 ;;
    BGE.S LR9 LR0 x_start_ok ;;
    SET LR9 CR0 ;;
x_start_ok:
    BEQ LR14 LR0 first_tap ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    BEQ LR0 LR0 tap_done ;;
first_tap:
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; INC LR14 1 ;;
tap_done:
    INC LR9 1 ;;
    {% for j in range(k - 1) %}
    BGE.S LR9 LR10 tap_row_done ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    INC LR9 1 ;;
    {% endfor %}
tap_row_done:
    INC LR11 1 ; INC LR7 1 ;;
    BLT.S LR7 LR8 tap_row ;;
    INC LR6 1 ; INC LR5 {{ stride }} ;;
    BLT.S LR6 {{ cr.outwidth }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ;;
    INC LR3 1 ; INC LR2 {{ stride }} ; BLT.S LR4 {{ cr.outheight }} row ;;
    ADD LR1 LR1 {{ cr.plane }} ; BLT.S LR3 {{ cr.rows }} channel ;;
    HALT ;;
