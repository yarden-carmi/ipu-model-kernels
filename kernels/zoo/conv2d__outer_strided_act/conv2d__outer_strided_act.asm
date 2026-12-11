{% set pitch = (in0_d2 + 127) // 128 %}
{% set chunks = (out0_d2 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}

{# Pre-padded, single-input 3x3: walk the coefficient lanes in tap order
   with both residual digits resident. Advance the indices in the MACs,
   and issue the next column's first source load in the previous MAC. #}
{% if cin == 1 and groups == 1 and kh == 3 and kw == 3 and stride == 1 and padding == 0 and pitch == chunks and in0_d2 == out0_d2 + 2 and in0_d3 == out0_d3 + 2 %}
{% macro tile_chunk(b) %}
    {% set right = b + 1 < pitch %}
    {% set lanes = cr.tail ~ '.L' if b == chunks - 1 else ds %}
    LD.MULT R0 LR1 {{ cr.weights }} ; ADD LR6 LR1 CR1 ; ADD LR5 LR2 {{ 'CR1' if b else 'CR0' }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    INC LR6 1 ; LD.MULT R1 LR6 {{ cr.weights }} ; SET LR7 CR0 ; SET LR9 LR10 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    {% for x in range(3) %}
    {% if right %}
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR10 ; SET LR8 CR0 {% if x %}; DEC LR9 5{% endif %} ;;
    {% else %}
    SET LR8 CR0 {% if x %}; DEC LR9 5{% endif %} ;;
    {% endif %}
    {% for y in range(3) %}
    MULT.RC.VE LR8 LR7 0 LR0 {{ ds }} {{ q }} ; ACC.ADD {% if y %}; INC LR9 3 ; INC LR8 1{% endif %} ;;
    MULT.RC.VE LR8 LR9 0 LR0 {{ ds }} {{ q }} ; ACC.ADD
    {%- if y < 2 %} ; INC LR7 3
    {%- elif x < 2 %} ; DEC LR7 5 ; INC LR5 {{ pitch - (1 if right else 0) }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0
    {%- else %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ lanes }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1
      {%- if b == chunks - 1 %} ; INC LR2 {{ pitch }} ; BLT.S LR2 LR11 tile_column{% endif %}
    {%- endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR10 CR0 ; SET LR11 {{ cr.width }} ;;
    INC LR10 128 ; DEC LR11 3 ;;
    {% if pitch == 2 %}ADD LR11 LR11 LR11 ;;{% endif %}
tile_channel:
    SET LR2 CR0 ;;
tile_column:
    {% for b in range(chunks) %}{{ tile_chunk(b) }}{% endfor %}
    ADD LR1 LR1 {{ cr.weight_step }} ;;
    BLT.S LR1 {{ cr.weights_end }} tile_channel ;;
    HALT ;;

{% else %}
{% macro chunk(b) %}
    LD.MULT R0 LR1 {{ cr.weights }} ; SET LR4 LR12 ; SET LR6 LR1 ;;
    SET LR11 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR6 1 ;;
ci_{{ b }}:
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    INC LR6 1 ; LD.MULT R1 LR6 {{ cr.weights }} ;;
    INC LR6 1 ;;
    {% for x in range(kw) %}
    SET LR5 LR2 ;;
    {% if x > padding %}INC LR5 {{ x-padding }} ;;{% elif x < padding %}DEC LR5 {{ padding-x }} ;;{% endif %}
    {% if padding %}
    BLT.S LR5 CR0 skip_{{ b }}_{{ x }} ;;
    BGE.S LR5 {{ cr.width }} skip_{{ b }}_{{ x }} ;;
    {% endif %}
    {% if pitch == 2 %}ADD LR5 LR5 LR5 ;;{% endif %}
    ADD LR5 LR5 LR4 {% if b %}; INC LR5 {{ b }}{% endif %} ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    {% if b > 0 %}
    DEC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
    {% endif %}
    {% if b + 1 < pitch %}
    INC LR5 1 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
    INC LR8 128 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    {% endif %}
    {% for y in range(kh) %}
    {% set shift = y - padding %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    INC LR8 {{ 128 + shift }} {% if y*kw+x %}; INC LR7 {{ y*kw+x }}{% endif %} ;;
    {% if b == 0 and shift < 0 %}INC LR9 {{ -shift }} ;;{% elif b + 1 == pitch and shift > 0 %}DEC LR9 {{ shift }} ;;{% endif %}
    MULT.RC.VE LR8 LR7 0 LR9 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR8 LR7 0 LR9 {{ ds }} {{ q }} ; ACC.ADD ; INC LR7 128 ;;
    {% endfor %}
skip_{{ b }}_{{ x }}:
    {% endfor %}
    ADD LR4 LR4 {{ cr.plane }} ; INC LR11 1 ; BLT.S LR11 {{ cr.channels }} ci_{{ b }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == chunks-1 else ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR13 CR0 ; SET LR12 CR0 ;;
channel:
    SET LR2 CR0 ;;
column:
    {% for b in range(chunks) %}{{ chunk(b) }}{% endfor %}
    SET LR10 CR0 ;;
    INC LR10 {{ out0_d3 - 1 }} ;;
    INC LR2 1 ; BLT.S LR2 LR10 column ;;
    ADD LR1 LR1 {{ cr.weight_step }} ; INC LR13 1 ; BLT.S LR13 {{ cr.out_group }} same_group ;;
    SET LR13 CR0 ; ADD LR12 LR12 {{ cr.group_plane }} ;;
same_group:
    BLT.S LR1 {{ cr.weights_end }} channel ;;
    HALT ;;
{% endif %}
