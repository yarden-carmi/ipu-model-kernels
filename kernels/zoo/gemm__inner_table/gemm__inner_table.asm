{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(value.bit_length()-1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if (value // (2**bit)) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro save(width, count, label) %}
{% if out0_d0 == 1 and out0_d1 == 1 %}
    SET LR1 CR0 ;; INC LR1 4 ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or n >= 96 else 'generic' }} {{ width }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR3 {{ count }} ;;
save_loop_{{ label }}:
    MULT.EE LR1 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.tail }}.H ;;
    INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; BLT.S LR1 LR3 save_loop_{{ label }} ;;
{% else %}
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or n >= 96 else 'generic' }} {{ width }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR10 ;;
    INC LR10 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
{% if out0_d0 != 1 or out0_d1 != 1 %}    INC LR10 19 ;;{% endif %}
    SET LR6 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR9 {{ cr.batches }} ;;
{% if act_out0 != 'sigmoid' and n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endif %}
batch:
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR15 {{ cr.channel_ds }} ;;
channel:
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    SET LR4 LR14 ; SET LR5 LR11 ; SET LR12 CR0 ;;
    SET LR6 CR0 ;;
{% for i in range((k - 1) // 255) %}    INC LR12 255 ;;{% endfor %}
{% if (k - 1) % 255 %}    INC LR12 {{ (k - 1) % 255 }} ;;{% endif %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% if k > 1 %}
    SET LR8 CR0 ;; INC LR8 128 ;;
dot:
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; DEC LR12 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    INC LR6 1 ;;
    BLT.S LR6 LR8 no_wrap ;;
    SET LR6 CR0 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
no_wrap:
    BLT.S CR0 LR12 dot ;;
{% endif %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ;;
    SET LR11 LR5 ;;
{% if act_out0 == 'sigmoid' %}
    SET LR1 CR0 ;;
{% for i in range(5) %}    LD.LUT {{ i }} {{ cr.lut }} LR1 ;; INC LR1 1 ;;{% endfor %}
    SET LR3 CR0 ; SET LR1 CR0 ;;
    INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    INC LR1 2 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    LD.MULT R0 LR13 {{ cr.b }} ; SET LR4 LR13 ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ;;
    SET LR4 LR13 ; LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.guard }} LR1 ;;
    SET LR4 LR13 ; SET LR8 CR0 ;;
    INC LR4 9 ; INC LR8 128 ; LD.MULT.CYCLIC LR4 {{ cr.b }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.b }} LR8 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    SET LR1 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;; INC LR1 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.guard }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
{% if n >= 96 %}
    SET LR1 CR0 ;;
    INC LR1 17 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
{% endif %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% if n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% for i in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
{% for i in range(8) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 {% endif %} ;;
    {% if not loop.last %}LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;{% endif %}
{% endfor %}
    SET LR1 CR0 ; SET LR4 LR13 ;;
    INC LR1 18 ; INC LR4 6 ;;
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
    DEC LR15 1 ;;
    BEQ LR15 CR0 last ;;
    {{ save(cr.full ~ '.L', 128, 'full') }}
    INC LR7 1 ; B channel ;;
last:
    {{ save(cr.tail ~ '.L', (n - 1) % 128 + 1, 'tail') }}
    INC LR14 {{ chunks }} ;;
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
{% if out0_d0 != 1 or out0_d1 != 1 %}
    {# Transpose the staged channel vectors into the required packed row layout. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR2 19 ;;
    {{ number('LR14', (n + 127) // 128) }}
    {{ number('LR15', out0_d1 * ((n + 127) // 128)) }}
transpose_channel:
    SET LR3 LR2 ; SET LR9 CR0 ;;
transpose_group:
    SET LR4 LR3 ; SET LR8 LR9 ; SET LR6 CR0 ;;
    SET LR13 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
transpose_pixel:
{% if out0_d0 <= 32 and 128 % out0_d0 == 0 %}
    SET LR5 LR4 ;;
{% for i in range(out0_d0) %}
    LD.MULT R0 LR5 {{ cr.guard }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.tail }}.H ;;
    INC LR6 1 ; ADD LR5 LR5 LR15 ;;
{% endfor %}
    {{ number('LR11', 128) }}
    BLT.S LR6 LR11 transpose_no_flush ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; SET LR6 CR0 ;;
    INC LR10 1 ; INC LR13 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
transpose_no_flush:
{% else %}
    SET LR5 LR4 ; SET LR7 CR0 ;;
transpose_batch:
    LD.MULT R0 LR5 {{ cr.guard }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.tail }}.H ;;
    INC LR6 1 ; INC LR7 1 ; ADD LR5 LR5 LR15 ;;
    {{ number('LR11', 128) }}
    BLT.S LR6 LR11 transpose_no_flush ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; SET LR6 CR0 ;;
    INC LR10 1 ; INC LR13 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
transpose_no_flush:
    {{ number('LR11', out0_d0) }}
    BLT.S LR7 LR11 transpose_batch ;;
{% endif %}
    INC LR8 1 ; ADD LR4 LR4 LR14 ;;
    {{ number('LR11', out0_d1) }}
    BEQ LR8 LR11 transpose_group_done ;;
    SET LR11 LR9 ;; INC LR11 64 ;;
    BLT.S LR8 LR11 transpose_pixel ;;
transpose_group_done:
    BEQ LR6 CR0 transpose_group_full ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR13 1 ;;
transpose_group_full:
    {{ number('LR11', (64 * out0_d0 + 127) // 128) }}
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
transpose_padding:
    BEQ LR13 LR11 transpose_padding_done ;;
    ACTIVATE.QUANTIZE identity {{ cr.pitch }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR13 1 ; B transpose_padding ;;
transpose_padding_done:
    INC LR9 64 ;;
    {{ number('LR11', 64 * ((n + 127) // 128)) }}
    ADD LR3 LR3 LR11 ;;
    {{ number('LR11', out0_d1) }}
    BLT.S LR9 LR11 transpose_group ;;
    INC LR1 1 ; INC LR12 1 ;;
    {{ number('LR11', 128) }}
    BLT.S LR1 LR11 transpose_same_block ;;
    SET LR1 CR0 ; INC LR2 1 ;;
transpose_same_block:
    {{ number('LR11', n) }}
    BLT.S LR12 LR11 transpose_channel ;;
{% endif %}
    HALT ;;
