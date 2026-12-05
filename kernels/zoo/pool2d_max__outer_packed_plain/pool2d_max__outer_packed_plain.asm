{% if channels == 128 %}
{% macro tap(first, ptr) %}
    LD.MULT.CYCLIC {{ ptr }} {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if first else '' }} ; INC {{ ptr }} 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
wide_plane:
    SET LR3 CR0 ; SET LR4 LR1 ;;
wide_row:
    SET LR5 CR0 ; SET LR6 LR4 ; ADD LR7 LR4 {{ cr.chunks }} ;;
wide_pixel:
    {{ tap(true, 'LR6') }}
    {{ tap(false, 'LR6') }}
    {{ tap(false, 'LR7') }}
    {{ tap(false, 'LR7') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR5 1 ;;
    INC LR2 1 ; BLT.S LR5 {{ cr.width }} wide_pixel ;;
    ADD LR4 LR4 {{ cr.chunks }} ; INC LR3 1 ;;
    ADD LR4 LR4 {{ cr.chunks }} ; BLT.S LR3 {{ cr.out0_d2 }} wide_row ;;
    ADD LR1 LR1 {{ cr.input_plane }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} wide_plane ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR14 63 ;;
plane:
    SET LR3 CR0 ; SET LR4 LR1 ;;
row:
    SET LR5 CR0 ; SET LR6 LR4 ; ADD LR7 LR4 {{ cr.chunks }} ;;
pixel:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT R1 LR7 {{ cr.in0 }} ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR10 64 ; INC LR11 128 ; INC LR12 191 ;;
    DEC LR8 1 ;;
channel_a:
{% for idx in ['LR9','LR10','LR11','LR12'] %}
    MULT.EE {{ idx }} CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR8 {{ cr.full }}.L{% if loop.first %} ; INC LR8 1 ; INC LR12 1{% else %} ; INC {{ ['LR9','LR10','LR11'][loop.index0 - 1] }} 1{% endif %}{% if loop.last %} ; BLT.S LR8 LR14 channel_a{% endif %} ;;
{% endfor %}
    INC LR6 1 ; INC LR7 1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT R1 LR7 {{ cr.in0 }} ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR10 64 ; INC LR11 128 ; INC LR12 191 ;;
    INC LR13 63 ;;
channel_b:
{% for idx in ['LR9','LR10','LR11','LR12'] %}
    MULT.EE {{ idx }} CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR13 {{ cr.full }}.L{% if loop.first %} ; INC LR13 1 ; INC LR12 1{% else %} ; INC {{ ['LR9','LR10','LR11'][loop.index0 - 1] }} 1{% endif %}{% if loop.last %} ; INC LR8 1 ; BLT.S LR8 LR14 channel_b{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR6 1 ; INC LR7 1 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.width }} pixel ;;
    ADD LR4 LR4 {{ cr.chunks }} ; INC LR3 1 ;;
    ADD LR4 LR4 {{ cr.chunks }} ;;
    BLT.S LR3 {{ cr.out0_d2 }} row ;;
    ADD LR1 LR1 {{ cr.input_plane }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
