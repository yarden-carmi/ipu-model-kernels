{% macro batch_boundary(tag, next_channel) %}
{% if in0_d0 > 1 %}
    SET LR11 CR0 ; SET LR12 LR8 ;;
{% for _ in range(in0_d1 // 255) %}    INC LR11 255 ;;{% endfor %}
{% if in0_d1 % 255 %}    INC LR11 {{ in0_d1 % 255 }} ;;{% endif %}
batch_mod_{{ tag }}:
    BLT.S LR12 LR11 batch_mod_done_{{ tag }} ;;
    SUB LR12 LR12 LR11 ; B batch_mod_{{ tag }} ;;
batch_mod_done_{{ tag }}:
    BNZ LR12 batch_continue_{{ tag }} ;;
    SUB LR1 LR1 {{ cr.segments }} ; SET LR11 CR0 ; SET LR0 CR0 ;;
    INC LR1 1 ;;
batch_rows_{{ tag }}:
    ADD LR1 LR1 {{ cr.rowstep }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.height }} batch_rows_{{ tag }} ;;
    B {{ next_channel }} ;;
batch_continue_{{ tag }}:
{% endif %}
{% endmacro %}
{% if k == 2 and stride == 2 and padding == 0 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR2 LR1 ; SET LR4 CR0 ;;
output_row:
    SET LR6 LR2 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
pixel:
    MULT.EE LR0 CR1 0 LR10 {{ full }} {{ q }} ; AGG.MAX.FIRST LR7 {{ one }} ; ADD LR9 LR6 {{ cr.segments }} ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR0 CR1 0 LR10 {{ full }} {{ q }} ; AGG.MAX LR7 {{ one }} ; ADD LR9 LR6 {{ cr.rowstep }} ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR0 CR1 0 LR10 {{ full }} {{ q }} ; AGG.MAX LR7 {{ one }} ; ADD LR9 LR9 {{ cr.segments }} ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR0 CR1 0 LR10 {{ full }} {{ q }} ; AGG.MAX LR7 {{ one }} ; INC LR5 1 ; ADD LR6 LR6 {{ cr.xstep }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    BEQ LR5 LR13 row_tail ; INC.MODP2 LR7 CR1 7 ;;
    BNZ LR7 pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B pixel ;;
row_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR2 LR2 {{ cr.ystep }} ;;
    INC LR3 1 ;;
    BLT.S LR4 {{ cr.yend }} output_row ; INC LR4 2 ;;
    INC LR8 1 ; INC.MODP2 LR0 CR1 7 ;;
    BEQ LR8 LR14 done ;;
    {{ batch_boundary('fast', 'channel') }}
    BNZ LR0 channel ;;
    INC LR1 1 ; B channel ;;
done:
    HALT ;;
{% else %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% macro taprow(y) %}
    SET LR11 LR4 ;;
{% if y %}    INC LR11 {{ y }} ;;{% endif %}
    BLT.S LR11 CR0 row_skip_{{ y }} ;;
    BGE.S LR11 {{ cr.height }} row_skip_{{ y }} ;;
    SET LR12 LR5 ; SET LR15 LR9 ; SET LR11 LR5 ;;
    INC LR11 {{ k }} ;;
tap_{{ y }}:
    BLT.S LR12 CR0 tap_skip_{{ y }} ;;
    BGE.S LR12 {{ cr.width }} tap_skip_{{ y }} ;;
    LD.MULT R0 LR15 {{ cr.in0 }} ;;
    BNZ LR13 tap_more_{{ y }} ;;
    MULT.EE LR0 CR1 0 LR10 {{ full }} {{ q }} ; AGG.MAX.FIRST LR7 {{ one }} ; SET LR13 CR1 ; B tap_skip_{{ y }} ;;
tap_more_{{ y }}:
    MULT.EE LR0 CR1 0 LR10 {{ full }} {{ q }} ; AGG.MAX LR7 {{ one }} ;;
tap_skip_{{ y }}:
    INC LR12 1 ; ADD LR15 LR15 {{ cr.segments }} ;;
    BLT.S LR12 LR11 tap_{{ y }} ;;
row_skip_{{ y }}:
{% if y < k - 1 %}    ADD LR9 LR9 {{ cr.rowstep }} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR10 CR0 ;;
generic_channel:
    SET LR2 LR1 ; SET LR4 CR0 ;;
{% for _ in range(padding) %}    SUB LR2 LR2 {{ cr.rowstep }} ; DEC LR4 1 ;;
    SUB LR2 LR2 {{ cr.segments }} ;;{% endfor %}
generic_row:
    SET LR6 LR2 ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% if padding %}    DEC LR5 {{ padding }} ;;{% endif %}
generic_pixel:
    SET LR9 LR6 ; SET LR13 CR0 ;;
{% for y in range(k) %}{{ taprow(y) }}{% endfor %}
    BEQ LR5 {{ cr.xend }} generic_tail ; INC.MODP2 LR7 CR1 7 ; INC LR5 {{ stride }} ; ADD LR6 LR6 {{ cr.xstep }} ;;
    BNZ LR7 generic_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B generic_pixel ;;
generic_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BEQ LR4 {{ cr.yend }} generic_channel_end ; INC LR4 {{ stride }} ; ADD LR2 LR2 {{ cr.ystep }} ;;
    B generic_row ;;
generic_channel_end:
    INC LR8 1 ; INC.MODP2 LR0 CR1 7 ;;
    BEQ LR8 LR14 generic_done ;;
    {{ batch_boundary('generic', 'generic_channel') }}
    BNZ LR0 generic_channel ;;
    INC LR1 1 ; B generic_channel ;;
generic_done:
    HALT ;;
{% endif %}
