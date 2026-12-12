{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
plane:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
row:
    SET LR4 CR0 ; SET LR12 LR13 ; SET LR10 CR0 ;;
{% if padding %}
    DEC LR4 {{ padding }} ;;
{% for _ in range(padding) %}    SUB LR12 LR12 {{ cr.segments }} ;;{% endfor %}
{% endif %}
pixel:
    SET LR5 LR2 ; SET LR7 CR0 ;;
    SET LR15 LR2 ;;
    INC LR15 {{ k }} ;;
    BGE.S LR5 CR0 y_clipped ;;
    SET LR5 CR0 ;;
y_clipped:
    SET LR6 LR5 ;;
{% if in0_d1 <= 256 %}
{% if in0_d1 > 128 %}
    SET LR3 CR0 ;;
    INC LR3 128 ;;
    BLT.S LR6 LR3 initial ;;
    DEC LR6 128 ; INC LR7 1 ;;
{% endif %}
{% else %}
y_div:
    SET LR3 CR0 ;;
    INC LR3 128 ;;
    BLT.S LR6 LR3 initial ;;
    DEC LR6 128 ; INC LR7 1 ; B y_div ;;
{% endif %}
initial:
    SET LR8 LR4 ; ADD LR9 LR12 LR7 ; SET LR3 CR0 ;;
initial_clip:
    BGE.S LR8 CR0 initial_load ;;
    INC LR8 1 ; ADD LR9 LR9 {{ cr.segments }} ; B initial_clip ;;
initial_load:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR3 {{ full }} {{ q }} ; AGG.MAX.FIRST LR10 {{ one }} ;;
{% for yy in range(k) %}
    BGE.S LR5 LR15 pixel_done ;;
    BGE.S LR5 {{ cr.height }} pixel_done ;;
    SET LR8 LR4 ; ADD LR9 LR12 LR7 ;;
{% for tap in range(k) %}
    BGE.S LR8 {{ cr.width }} next_y_{{ yy }} ;;
    BLT.S LR8 CR0 skip_x_{{ yy }}_{{ tap }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR3 {{ full }} {{ q }} ; AGG.MAX LR10 {{ one }} ;;
skip_x_{{ yy }}_{{ tap }}:
    INC LR8 1 ; ADD LR9 LR9 {{ cr.segments }} ;;
{% endfor %}
next_y_{{ yy }}:
    INC LR5 1 ; INC.MODP2 LR6 CR1 7 ;;
    BNZ LR6 next_ky_{{ yy }} ;;
    INC LR7 1 ;;
next_ky_{{ yy }}:
    SET LR3 CR0 ;;
{% endfor %}
pixel_done:
    BEQ LR4 {{ cr.xend }} row_tail ; INC.MODP2 LR10 CR1 7 ;;
    BNZ LR10 advance_x ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
advance_x:
    INC LR4 {{ stride }} ;;
{% for _ in range(stride) %}    ADD LR12 LR12 {{ cr.segments }} ;;{% endfor %}
    B pixel ;;
row_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BEQ LR2 {{ cr.yend }} plane_done ;;
    INC LR2 {{ stride }} ; B row ;;
plane_done:
    BEQ LR1 {{ cr.planes }} done ;;
    INC LR1 1 ; ADD LR13 LR13 {{ cr.plane_rows }} ; B plane ;;
done:
    HALT ;;
