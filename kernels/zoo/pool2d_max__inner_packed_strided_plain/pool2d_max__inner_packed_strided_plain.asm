{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set partial_slab = (in0_d2 * in0_d3) % 128 %}

{# Stream the merge view in logical order, skipping each stored slab's tail. #}
{% macro step(row, lane, pos, tag) %}
    INC.MODP2 {{ lane }} CR1 7 {% if partial_slab %}; INC {{ pos }} 1{% endif %} ;;
{% if partial_slab %}
    BEQ {{ pos }} {{ cr.slab }} slab_{{ tag }} ;;
{% endif %}
    BNE {{ lane }} CR0 stepped_{{ tag }} ;;
{% if partial_slab %}
    BEQ CR0 CR0 row_{{ tag }} ;;
slab_{{ tag }}:
    SET {{ pos }} CR0 ; SET {{ lane }} CR0 ;;
row_{{ tag }}:
{% endif %}
    INC {{ row }} 1 ;;
stepped_{{ tag }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
horizontal_row:
    SET LR7 CR0 ; SET LR13 CR0 ; SET LR10 CR0 ;;
{% if padding %}    DEC LR7 {{ padding }} ;;{% endif %}
horizontal_x:
    BGE.S LR13 LR7 horizontal_begin ;;
    {{ step('LR1', 'LR2', 'LR3', 'start') }}
    INC LR13 1 ; BEQ CR0 CR0 horizontal_x ;;
horizontal_begin:
    SET LR5 LR2 ; SET LR8 LR7 ; SET LR4 LR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR7 CR0 horizontal_clip ;;
    INC LR8 {{ k }} ; SET LR9 LR13 ; SET LR6 LR3 ; BGE.S LR7 {{ cr.tail }}.H horizontal_clip_ready ;;
    BGE.S LR2 {{ cr.width }}.H horizontal_clip_ready ;;
{% if partial_slab %}
    BLT.S LR15 LR3 horizontal_clip_ready ;;
{% endif %}
{# An interior window with more taps than the stride proves that the
   next start stays in this physical row and slab. Advance it in the taps. #}
{% for tap in range(k) %}
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR10 {{ one }}{% if not loop.first %} ; INC LR5 1{% endif %}{% if loop.first and k > stride %} ; INC LR2 {{ stride }} ; INC LR13 {{ stride }}{% if partial_slab %} ; INC LR3 {{ stride }}{% endif %}{% endif %}{% if loop.last %} ; BEQ LR7 {{ cr.xend }} horizontal_tail{% endif %} ;;
{% endfor %}
{% if k > stride %}
    {# The interior taps already advanced the packed cursor to the next start.
       Branch on the old output lane while advancing it for that next window. #}
    INC.MODP2 LR10 CR1 7 ; INC LR7 {{ stride }} ; BNE LR10 {{ cr.height }}.H horizontal_begin ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR11 ;;
    INC LR11 1 ; BEQ CR0 CR0 horizontal_begin ;;
{% else %}
    BEQ CR0 CR0 horizontal_done ;;
{% endif %}
horizontal_clip:
    INC LR8 {{ k }} ; SET LR9 LR13 ; SET LR6 LR3 ;;
horizontal_clip_ready:
    BLT.S LR8 {{ cr.width }}.L horizontal_first ;;
    SET LR8 {{ cr.width }}.L ;;
horizontal_first:
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR10 {{ one }} ; INC LR9 1 ;;
{# The clipped path may cross either kind of packed-row boundary. #}
{% for tap in range(1, k) %}
    BGE.S LR9 LR8 horizontal_done ;;
    {{ step('LR4', 'LR5', 'LR6', 'tap' ~ tap) }}
    BNE LR5 CR0 tap_loaded_{{ tap }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
tap_loaded_{{ tap }}:
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR10 {{ one }} ; INC LR9 1 ;;
{% endfor %}
horizontal_done:
    BEQ LR7 {{ cr.xend }} horizontal_tail ; INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 horizontal_advance ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR11 ;;
    INC LR11 1 ;;
horizontal_advance:
    INC LR7 {{ stride }} ; BEQ CR0 CR0 horizontal_x ;;
horizontal_tail:
    ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.pooled }} LR11 ;;
    INC LR11 1 ; BEQ LR12 {{ cr.input_rows }} vertical_setup ;;
horizontal_finish_row:
    {{ step('LR1', 'LR2', 'LR3', 'finish') }}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.width }}.L horizontal_finish_row ;;
    INC LR12 1 ; BEQ CR0 CR0 horizontal_row ;;

{# Pool the horizontal maxima a whole row segment at a time. #}
vertical_setup:
    SET LR1 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ; SET LR6 CR0 ;;
vertical_plane_size:
    ADD LR15 LR15 LR14 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.height }}.L vertical_plane_size ;;
vertical_plane:
    SET LR7 CR0 ; SET LR2 LR1 ;;
{% if padding %}
    DEC LR7 {{ padding }} ;;
{% for _ in range(padding) %}    SUB LR2 LR2 LR14 ;;{% endfor %}
{% endif %}
vertical_y:
    SET LR13 CR0 ; SET LR3 LR2 ;;
vertical_segment:
    SET LR4 LR3 ; SET LR9 LR7 ; SET LR8 LR7 ;;
    INC LR8 {{ k }} ;;
    BLT.S LR8 {{ cr.height }}.L vertical_clip_top ;;
    SET LR8 {{ cr.height }}.L ;;
vertical_clip_top:
    BGE.S LR9 CR0 vertical_first_load ;;
    INC LR9 1 ; ADD LR4 LR4 LR14 ; BEQ CR0 CR0 vertical_clip_top ;;
vertical_first_load:
    LD.MULT.CYCLIC LR4 {{ cr.pooled }} LR0 ; DEC LR8 1 ;;
    BGE.S LR9 LR8 vertical_single ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.MAX.FIRST ; INC LR9 1 ; ADD LR4 LR4 LR14 ; LD.MULT.CYCLIC LR4 {{ cr.pooled }} LR0 ;;
    BGE.S LR9 LR8 vertical_last ;;
vertical_next:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; INC LR9 1 ; ADD LR4 LR4 LR14 ; LD.MULT.CYCLIC LR4 {{ cr.pooled }} LR0 ;;
    BLT.S LR9 LR8 vertical_next ;;
vertical_last:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; BEQ CR0 CR0 vertical_store ;;
vertical_single:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.MAX.FIRST ;;
vertical_store:
    INC LR13 1 ;;
    BEQ LR13 LR14 vertical_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR11 ; INC LR3 1 ;;
    INC LR11 1 ; BEQ CR0 CR0 vertical_segment ;;
vertical_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; BEQ LR7 {{ cr.yend }} vertical_plane_done ;;
{% for _ in range(stride) %}    ADD LR2 LR2 LR14 ;;{% endfor %}
    INC LR7 {{ stride }} ; BEQ CR0 CR0 vertical_y ;;
vertical_plane_done:
    ADD LR1 LR1 LR15 ; INC LR12 1 ; BLT.S LR12 {{ cr.planes }} vertical_plane ;;
    HALT ;;
