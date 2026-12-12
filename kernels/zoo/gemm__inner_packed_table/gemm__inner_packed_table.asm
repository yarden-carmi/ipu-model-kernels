{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR1 ; INC LR1 1 ;;
{% endfor %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ; SET LR12 CR0 ; INC LR1 16 ;;
    INC LR12 128 ; DEC LR2 1 ;;
pixel:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    DEC LR4 1 ; DEC LR5 1 ;;
tile:
    SET LR6 LR9 ; SET LR7 LR8 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR5 {{cr.b}} LR0 ; INC LR5 1 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; {{'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD'}} {% if i < 2 %}; LD.MULT.CYCLIC LR5 {{cr.b}} LR0 ; INC LR5 1{% else %}; LD.MULT R0 LR6 {{cr.in0}}{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% if k % 128 == 0 %}
{% for chunk in range(k // 128) %}
    SET LR10 CR0 ;;
    INC LR10 126 ;;
fast_tap_{{chunk}}:
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR7 1 ; BLT.S LR7 LR10 fast_tap_{{chunk}} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR6 1 ; SET LR7 CR0 ;;
{% if not loop.last %}
    LD.MULT R0 LR6 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% endif %}
{% endfor %}
{% else %}
tap:
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR7 1 ; INC LR10 1 ;;
    BEQ LR7 LR12 next_row ;;
continue_tap:
    BEQ LR10 {{cr.k}} end_tap ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; B tap ;;
next_row:
    SET LR7 CR0 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.in0}} ; B continue_tap ;;
end_tap:
{% endif %}
    LD.MULT R0 LR0 {{cr.guard}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
    INC LR14 1 ;;
    BEQ LR14 {{cr.tiles}} last_tile ;;
    ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.out0}} LR2 ; INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{cr.tail}}.L {{oq}} {{cr.out0}} LR2 ; INC LR2 1 ;;
    SET LR9 LR6 ; SET LR8 LR7 ; INC LR3 1 ;;
    INC LR11 1 ; INC LR15 1 ;;
    BEQ LR3 {{cr.m}} done ;;
    BEQ LR15 {{cr.in0_d1}} next_batch ;;
    BEQ LR11 LR1 next_group ;;
    B pixel ;;
next_batch:
    SET LR15 CR0 ;;
next_group:
{% for i in range(((16 * in0_d2 + 127) // 128 + 254) // 255) %}
    INC LR13 {{ [255, (16 * in0_d2 + 127) // 128 - 255 * i] | min }} ;;
{% endfor %}
    SET LR11 CR0 ; SET LR8 CR0 ;;
    SET LR9 LR13 ; B pixel ;;
done:
    HALT ;;
