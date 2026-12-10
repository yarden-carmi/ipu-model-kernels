{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro load_lut(table, ptr='LR1') %}
    SET {{ ptr }} CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} {{ ptr }} ;;
    INC {{ ptr }} 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;;
{{ load_lut(cr.lut) }}
    SET LR0 CR0 ; SET LR9 {{ cr.batches }} ;;
{% if act_out0 not in ['sigmoid', 'quick_gelu'] and n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    INC LR1 32 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endif %}
batch:
{% if n <= 64 %}
    {# Reduce along K and place each channel in the current token's row. #}
    SET LR14 CR0 ; LD.MULT R0 LR0 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    SET LR5 CR0 ; SET LR7 CR0 ;;
small_channel:
    SET LR11 LR2 ; SET LR12 CR0 ;;
    INC LR12 {{ (k + 127) // 128 }} ;;
small_chunk:
    LD.MULT R0 LR5 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR14 {{ ds }} ; INC LR5 1 ; INC LR11 1 ; DEC LR12 1 ;;
    BLT.S CR0 LR12 small_chunk ;;
    INC LR14 1 ; INC LR7 1 ;;
{% if n > 1 %}
    BLT.S LR7 {{ cr.channel_config }}.H small_channel ;;
{% endif %}
{% else %}
    SET LR7 CR0 ; SET LR5 CR0 ; SET LR15 {{ cr.channel_config }}.L ;;
tile:
    SET LR11 LR2 ;;
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
{% macro chunk(width, name) %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; {% if width == 2 %}DEC LR8 1 ; {% elif width > 3 %}INC LR8 {{ width - 3 }} ; {% endif %}LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% if width > 1 %}
dot_{{ name }}:
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; BLT.S LR1 LR8 dot_{{ name }} ;;
{% endif %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; INC LR11 1 ; INC LR1 1 ;;
{% endmacro %}
{% for c in range(k // 128) %}
    {{ chunk(128, c) }}
{% endfor %}
{% if k % 128 %}
    {{ chunk(k % 128, 'tail') }}
{% endif %}
{% endif %}
{% if act_out0 == 'sigmoid' %}
{% set sd = cr.tail ~ '.L' if n <= 128 else ds %}
{{ load_lut(cr.lut) }}
    {# Save x/2 so the negative tail can be evaluated after the central table. #}
    SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR3 1 ; INC LR6 2 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    LD.MULT R0 LR13 {{ cr.b }} ; SET LR4 LR13 ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ sd }} {{ oq }} {{ cr.guard }} LR0 ;;
    {# For x < -6, sigmoid(x) is sigmoid(-6) * exp(x+6) to within 0.25%.
       Compute -(x/2+3), keeping both parts of the residual as it is clipped. #}
    SET LR4 LR13 ; LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR6 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR6 ;;
    SET LR4 LR13 ; SET LR8 CR0 ;;
    INC LR4 9 ; INC LR8 128 ; LD.MULT.CYCLIC LR4 {{ cr.b }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.b }} LR8 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR6 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    {# Roundoff in the two-part reconstruction can only matter near zero. #}
{{ load_lut(cr.lut_exp2) }}
    ACTIVATE.QUANTIZE exp2 {{ sd }} {{ oq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.guard }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
{% else %}
{% if n >= 96 and act_out0 != 'quick_gelu' %}
    SET LR1 CR0 ;;
    INC LR1 33 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
{% endif %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% if n >= 96 and act_out0 != 'quick_gelu' %}
    SET LR4 LR13 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% for i in range(15) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 32 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
{% for i in range(16) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 {% endif %} ;;
{% endfor %}
    SET LR1 CR0 ; SET LR4 LR13 ;;
    INC LR1 34 ; INC LR4 6 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
    DEC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
    INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ;;
{% endif %}
{% endif %}
{% if n > 64 %}
    DEC LR15 1 ;;
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or (act_out0 != 'quick_gelu' and n >= 96) else 'generic' }} {{ ds }} {{ oq }} {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR7 1 ;;
    B tile ;;
last:
{% endif %}
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or (act_out0 != 'quick_gelu' and n >= 96) else 'generic' }} {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
