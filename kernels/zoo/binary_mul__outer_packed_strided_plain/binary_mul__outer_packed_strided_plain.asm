{% set P = 4 if out0_d1 <= 32 else (2 if out0_d1 <= 64 else 1) %}
{% macro element(src, nextreg, prefetch, branch='') %}
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1{% if prefetch %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.c1 }} LR2{% endif %} ;;
    MULT.RC.VE LR1 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L{% if prefetch %} ; INC LR10 4 ; LD.MULT {{ nextreg }} LR10 {{ cr.in0 }}{% endif %} ;;
    MULT.RC.VE LR3 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L{% if prefetch %} ; LD.MULT.CYCLIC LR8 {{ cr.c0 }} LR1{% else %} ; INC LR8 1 ; INC LR10 4{% endif %}{% if branch %} ; INC LR7 1 ; BLT.S LR7 {{ cr.channels }} {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    ADD LR3 LR2 LR2 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    DEC LR9 1 ;;
{% for b in range(in0_d0) %}
    SET LR13 CR0 ;;
pixel_block_{{ b }}:
    SET LR5 CR0 ; SET LR12 CR0 ;;
pixel_group_{{ b }}:
    SET LR15 LR6 ; SET LR8 CR0 ; SET LR11 CR0 ;;
chunk_{{ b }}:
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for p in range(P) %}
    SET LR10 LR15 ; SET LR7 CR0 ;;
{% if p %}
    SUB LR8 LR8 {{ cr.channel_step }} ; INC LR5 1 ;;
{% endif %}
    SET LR14 LR5 ; SET LR3 CR0 ;;
    INC LR14 128 ; INC LR3 16 ;;
    LD.MULT.CYCLIC LR8 {{ cr.c0 }} LR1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
channel_{{ b }}_{{ p }}:
    {{ element('LR5', 'R1', true) }}
    {{ element('LR14', 'R0', true, 'channel_' ~ b ~ '_' ~ p) }}
    {{ element('LR5', 'R1', true) }}
    {{ element('LR14', 'R0', false) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; SET LR15 LR10 ;;
{% if P > 1 %}
    DEC LR5 {{ P - 1 }} ;;
{% endif %}
    INC LR11 1 ; BLT.S LR11 {{ cr.chunks }} chunk_{{ b }} ;;
    INC LR5 {{ P }} ; INC LR12 1 ; BLT.S LR12 {{ cr.groups }} pixel_group_{{ b }} ;;
    SET LR14 CR0 ;;
    INC LR14 3 ;;
    INC LR6 1 ; INC LR13 1 ; BLT.S LR13 LR14 pixel_block_{{ b }} ;;
{% if not loop.last %}
{% for i in range((in0_d2 * 4 - 4 + 254) // 255) %}
    INC LR6 {{ 255 if i < (in0_d2 * 4 - 4) // 255 else (in0_d2 * 4 - 4) % 255 }} ;;
{% endfor %}
{% endif %}
{% endfor %}
    HALT ;;
