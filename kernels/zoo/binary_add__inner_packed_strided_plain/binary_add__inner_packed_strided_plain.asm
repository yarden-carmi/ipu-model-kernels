{% macro chunk(c, b) %}
    LD.MULT R1 LR3 {{ cr.in1 }} ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR8 LR0 ;;
    INC LR8 128 ;;
gather_{{ b }}_{{ c }}:
    SET LR4 LR5 ; SET LR6 CR0 ;;
plane_{{ b }}_{{ c }}:
    BLT.S LR4 {{ cr.plane }} row_{{ b }}_{{ c }} ;;
    SUB LR4 LR4 {{ cr.plane }} ; ADD LR6 LR6 {{ cr.pitch }} ; B plane_{{ b }}_{{ c }} ;;
row_{{ b }}_{{ c }}:
    SET LR7 LR4 ;;
divide_large_{{ b }}_{{ c }}:
    BLT.S LR7 LR15 divide_medium_{{ b }}_{{ c }} ;;
    SUB LR7 LR7 LR15 ; INC LR6 64 ; B divide_large_{{ b }}_{{ c }} ;;
divide_medium_{{ b }}_{{ c }}:
    BLT.S LR7 LR10 divide_{{ b }}_{{ c }} ;;
    SUB LR7 LR7 LR10 ; INC LR6 8 ; B divide_medium_{{ b }}_{{ c }} ;;
divide_{{ b }}_{{ c }}:
    BLT.S LR7 LR14 load_{{ b }}_{{ c }} ;;
    DEC LR7 128 ; INC LR6 1 ; B divide_{{ b }}_{{ c }} ;;
load_{{ b }}_{{ c }}:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    INC LR2 1 ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ;;
    INC LR8 1 ; ADD LR5 LR5 {{ cr.step }} ;;
    BLT.S LR2 LR13 gather_{{ b }}_{{ c }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if c == (out0_d2 - 1) // 128 else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    ADD LR10 LR14 LR14 ;;
    ADD LR10 LR10 LR10 ;;
    ADD LR10 LR10 LR10 ;;
    ADD LR15 LR10 LR10 ;;
    ADD LR15 LR15 LR15 ;;
    ADD LR15 LR15 LR15 ;;
{% for b in range(out0_d0) %}
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ b }} ;;
token_{{ b }}:
    SET LR5 LR12 ;;
{% for c in range((out0_d2 + 127) // 128) %}
    SET LR13 CR0 ;;
    INC LR13 {{ ([128, out0_d2 - c * 128] | min) - 1 }} ;;
    {{ chunk(c, b) }}
{% endfor %}
    INC LR11 1 ; INC LR12 {{ out0_d0 }} ;;
    BLT.S LR11 {{ cr.rows }} token_{{ b }} ;;
{% endfor %}
    HALT ;;
