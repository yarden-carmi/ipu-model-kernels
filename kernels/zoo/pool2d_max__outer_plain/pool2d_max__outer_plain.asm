{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
plane:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;; {% endif %}
row:
    SET LR13 LR12 ; SET LR4 LR2 ; SET LR14 LR2 ;;
    INC LR14 {{ k }} ; BGE.S LR4 CR0 yclip ;;
    SET LR4 CR0 ;;
yclip:
    SET LR15 CR0 ;;
    BEQ LR4 CR0 yready ;;
yaddr:
    ADD LR13 LR13 {{ cr.segments }} ; INC LR15 1 ;;
    BLT.S LR15 LR4 yaddr ;;
yready:
    SET LR7 CR0 ; SET LR15 CR0 ;;
vertical_chunk:
    SET LR4 LR2 ; ADD LR8 LR13 LR7 ; SET LR11 CR0 ;;
    BGE.S LR4 CR0 vertical_tap ;;
    SET LR4 CR0 ;;
vertical_tap:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    BNZ LR11 vertical_next ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.MAX.FIRST ; SET LR11 CR1 ; B vertical_advance ;;
vertical_next:
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.MAX ;;
vertical_advance:
    INC LR4 1 ; ADD LR8 LR8 {{ cr.segments }} ;;
    BGE.S LR4 LR14 vertical_store ;;
    BLT.S LR4 {{ cr.height }} vertical_tap ;;
vertical_store:
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.horizontal }} LR7 ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.segments }} vertical_chunk ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR15 CR0 ;;
{% if padding %}    DEC LR3 {{ padding }} ;; {% endif %}
pixel:
    SET LR11 CR0 ;;
    SET LR5 LR3 ; SET LR9 LR3 ;;
    INC LR9 {{ k }} ; BGE.S LR5 CR0 xclip_0 ;;
    SET LR5 CR0 ;;
{% for tap in range(k) %}
xclip_{{ tap }}:
    SET LR6 LR5 ; SET LR7 CR0 ;;
segment_{{ tap }}:
{% if (in0_d1 + 127) // 128 <= 32 %}
{% if in0_d1 > 128 %}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
{% for _ in range((in0_d1 - 1) // 128) %}
    BLT.S LR6 LR15 loaded_{{ tap }} ;;
    DEC LR6 128 ; INC LR7 1 ;;
{% endfor %}
{% endif %}
{% else %}
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR6 LR15 loaded_{{ tap }} ;;
    DEC LR6 128 ; INC LR7 1 ; B segment_{{ tap }} ;;
{% endif %}
loaded_{{ tap }}:
    SET LR15 CR0 ; LD.MULT R0 LR7 {{ cr.horizontal }} ;;
{% if tap == 0 %}
    MULT.EE LR6 CR1 0 LR15 {{ full }} {{ q }} ; AGG.MAX.FIRST LR10 {{ one }} ;;
{% else %}
    MULT.EE LR6 CR1 0 LR15 {{ full }} {{ q }} ; AGG.MAX LR10 {{ one }} ;;
{% endif %}
    INC LR5 1 ;;
    BGE.S LR5 LR9 pixeldone ;;
{% if not loop.last %}    BGE.S LR5 {{ cr.width }} pixeldone ;; {% endif %}
{% endfor %}
pixeldone:
    BEQ LR3 {{ cr.xend }} rowtail ; INC.MODP2 LR10 CR1 7 ;;
    BNZ LR10 advance ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
advance:
    INC LR3 {{ stride }} ; B pixel ;;
rowtail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BEQ LR2 {{ cr.yend }} planeend ;;
    INC LR2 {{ stride }} ; B row ;;
planeend:
    BEQ LR1 {{ cr.planes }} done ;;
    INC LR1 1 ; ADD LR12 LR12 {{ cr.plane_rows }} ; B plane ;;
done:
    HALT ;;
