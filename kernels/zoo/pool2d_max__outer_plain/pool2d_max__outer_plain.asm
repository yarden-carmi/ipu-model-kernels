{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set lanes = cr.lanes ~ '.L' %}
{% set window = cr.lanes ~ '.H' %}
{% macro tap(mode) %}MULT.EE LR6 CR1 0 LR5 {{ full }} {{ q }} ; AGG.MAX{{ mode }} LR10 {{ one }}{% endmacro %}
{# Full windows within one lane segment need no tap-loop setup or branches. #}
{% macro interior() %}
    SET LR9 LR12 ; SET LR15 LR4 ; BGE.S LR11 CR0 clipped_pixel ;;
    INC LR15 {{ k - 1 }} ; BLT.S LR4 CR0 clipped_pixel ;;
    BGE.S LR15 {{ cr.width }} clipped_pixel ; SET LR15 LR7 ;;
    INC LR15 {{ k - 2 }} ;;
    BNE LR15 LR3 clipped_pixel ;;
    # A cyclic read starting within three lanes of a 16-lane boundary
    # presents the entire Y window to one reduction, with no repacking.
    SET LR6 LR7 ; SET LR15 CR0 ;;
    INC LR6 3 ; INC LR15 7 ;;
    INC.MODP2 LR6 CR0 4 ;;
    BLT.S LR6 LR15 vector_pixel ;;
{% for x in range(k) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR6 LR7 ;;
{% for y in range(k) %}
    {{ tap('.FIRST' if x == 0 and y == 0 else '') }}{% if not loop.first %} ; INC LR6 1{% elif x + 1 < k %} ; ADD LR9 LR9 {{ cr.segments }}{% endif %} ;;
{% endfor %}
{% endfor %}
    B pixel_done ;;
vector_pixel:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR5 ;;
{% for x in range(k) %}
    MULT.RC.VE LR7 CR1 0 LR5 {{ full }} {{ q }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR10 {{ window }}{% if not loop.last %} ; ADD LR9 LR9 {{ cr.segments }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR5{% endif %} ;;
{% endfor %}
    B pixel_done ;;
clipped_pixel:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
plane:
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
row:
    # Clip Y once for the entire output row. Split it at the input lane boundary.
    SET LR7 LR2 ; SET LR3 LR2 ; SET LR14 CR0 ;;
    INC LR3 {{ k }} ; BGE.S LR7 CR0 clip_bottom ;;
    SET LR7 CR0 ;;
clip_bottom:
    BLT.S LR3 {{ cr.height }} locate_segment ;;
    SET LR3 {{ cr.height }} ;;
locate_segment:
{% if in0_d1 > 128 %}
    BLT.S LR7 {{ lanes }} split_segment ;;
    DEC LR7 128 ; DEC LR3 128 ; INC LR14 1 ; B locate_segment ;;
split_segment:
{% endif %}
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% if in0_d1 > 128 %}
    DEC LR3 1 ;;
    BLT.S LR3 {{ lanes }} lane_limits ;;
    # LR3 is now the last lane before splitting, not the exclusive end.
    SUB LR11 LR3 {{ lanes }} ; SET LR3 {{ lanes }} ;;
    DEC LR3 1 ;;
lane_limits:
{% else %}
    DEC LR3 1 ;;
{% endif %}
    # The branch sees the old lane index; MULT sees the incremented one.
    DEC LR3 1 ;;
    SET LR4 CR0 ; ADD LR12 LR13 LR14 ; SET LR10 CR0 ;;
    SET LR5 CR0 ;;
{% if padding %}
    DEC LR4 {{ padding }} ;;
{% for _ in range(padding) %}    SUB LR12 LR12 {{ cr.segments }} ;;{% endfor %}
{% endif %}
pixel:
{% if k >= 3 %}
    {{ interior() }}
{% endif %}
    SET LR8 LR4 ; SET LR9 LR12 ; SET LR15 LR4 ;;
    INC LR15 {{ k }} ;;
    BLT.S LR15 {{ cr.width }} clip_left ;;
    SET LR15 {{ cr.width }} ;;
clip_left:
{% if padding %}
    BGE.S LR8 CR0 seed ;;
    SET LR8 CR0 ; ADD LR9 LR13 LR14 ;;
{% endif %}
seed:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR6 LR7 ; DEC LR15 1 ;;
    {{ tap('.FIRST') }} ;;
column:
    SET LR6 LR7 ;;
    DEC LR6 1 ;;
first_segment:
    {{ tap('') }} ; INC LR6 1 ; BLT.S LR6 LR3 first_segment ;;
{% if in0_d1 > 128 %}
    BLT.S LR11 CR0 column_done ; ADD LR6 LR9 CR1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    SET LR6 CR0 ; DEC LR11 1 ;;
    DEC LR6 1 ;;
second_segment:
    {{ tap('') }} ; INC LR6 1 ; BLT.S LR6 LR11 second_segment ;;
    INC LR11 1 ;;
{% endif %}
column_done:
    BEQ LR8 LR15 pixel_done ; INC LR8 1 ; ADD LR9 LR9 {{ cr.segments }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; B column ;;
pixel_done:
    BEQ LR4 {{ cr.xend }} row_tail ; INC.MODP2 LR10 CR1 7 ;;
    BNZ LR10 advance_x ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
advance_x:
{% for _ in range(stride - 1) %}    ADD LR12 LR12 {{ cr.segments }} ;;{% endfor %}
    INC LR4 {{ stride }} ; ADD LR12 LR12 {{ cr.segments }} ; B pixel ;;
row_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; BEQ LR2 {{ cr.yend }} plane_done ;;
    INC LR2 {{ stride }} ; B row ;;
plane_done:
    BEQ LR1 {{ cr.planes }} done ;;
    INC LR1 1 ; ADD LR13 LR13 {{ cr.plane_rows }} ; B plane ;;
done:
    HALT ;;
