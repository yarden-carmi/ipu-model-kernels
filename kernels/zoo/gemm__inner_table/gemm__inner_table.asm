{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% set narrow = n <= 8 and chunks <= 4 %}
{% set dot_tail = not narrow and n % 128 > 0 and n % 128 < 64 and chunks <= 4 %}
{% set slots = ['LR0', 'LR2', 'LR5', 'LR6'] %}
{% macro load_lut(table, ptr) %}
    SET {{ ptr }} CR0 ; LD.LUT 0 {{ table }} {{ ptr }} ;;
{% for i in range(1, 5) %}
    INC {{ ptr }} 1 ; LD.LUT {{ i }} {{ table }} {{ ptr }} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    SET LR6 CR0 ;;
{% if act_out0 != 'sigmoid' %}
    {{ load_lut(cr.lut, 'LR0') }}
{% endif %}
    SET LR0 CR0 ; SET LR9 {{ cr.batches }} ;;
{% if act_out0 != 'sigmoid' and n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endif %}
{% if narrow %}
    # Keep K tiles resident across all output channels in this row.
    SET LR2 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR2 128 ; INC LR5 128 ; INC LR6 128 ;;
    INC LR5 128 ; INC LR6 128 ;;
    INC LR6 128 ;;
    DEC LR10 1 ; DEC LR14 1 ;;
batch:
    SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{ cr.b }} ;;
{% for slot in slots[:chunks] %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} {{ slot }} ; INC LR14 1 {% if loop.first %}; MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; DEC LR11 1 {% endif %} ;;
{% endfor %}
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
{% macro dot_lane(col) %}
{% for slot in slots[:chunks] %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR12 {{ ds }} {% if not (col == n - 1 and loop.last) %}; LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 {% endif %} {% if col and loop.first %}; INC LR12 1 {% endif %} ;;
{% endfor %}
{% endmacro %}
{% for col in range(n) %}
    {{ dot_lane(col) }}
{% endfor %}
{% else %}
batch:
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR15 {{ cr.channel_ds }} ;;
channel:
    LD.MULT R0 LR7 {{ cr.b }} ; SET LR4 LR14 ; SET LR5 LR11 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; DEC LR5 1 ;;
{% if dot_tail %}
    BEQ LR15 CR1 dot_tail ;;
{% endif %}
{% for chunk in range(chunks) %}
{% set width = [128, k - chunk * 128] | min %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
{% if width > 1 %}
    DEC LR6 1 ; SET LR8 CR0 ;;
{% if width > 3 %}    INC LR8 {{ width - 3 }} ;;{% elif width == 2 %}    DEC LR8 1 ;;{% endif %}
dot_{{ chunk }}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR8 dot_{{ chunk }} ;;
{% else %}
    DEC LR6 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 {% if not loop.last %}; INC LR4 1 {% endif %} ;;
{% endfor %}
    INC LR5 1 ; SET LR1 CR0 ;;
    SET LR11 LR5 ; INC LR1 17 ;;
{% if dot_tail %}
    B dot_done ;;
dot_tail:
    SET LR2 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR2 128 ; INC LR5 128 ; INC LR6 128 ;;
    INC LR5 128 ; INC LR6 128 ;;
    INC LR6 128 ;;
    DEC LR4 1 ;;
{% for slot in slots[:chunks] %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ slot }} ; INC LR4 1 ;;
{% endfor %}
    SET LR5 LR11 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
    {% for chunk in range(chunks) %}INC LR5 {{ [128, k - chunk * 128] | min }} ;;{% endfor %}
    DEC LR5 1 ;;
    SET LR8 CR0 ;;
    INC LR8 {{ n % 128 - 1 }} ;;
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
dot_tail_loop:
{% for slot in slots[:chunks] %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR12 {{ ds }} ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 {% if loop.first %}; INC LR12 1 {% endif %}{% if loop.last %}; BLT.S LR12 LR8 dot_tail_loop {% endif %} ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 17 ;;
dot_done:
{% endif %}
{% endif %}
{% if act_out0 == 'sigmoid' %}
    {{ load_lut(cr.lut, 'LR1') }}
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
    {{ load_lut(cr.lut_exp2, 'LR1') }}
    ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.guard }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
{% if n >= 96 %}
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
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 {% endif %} ;;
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
{% if narrow %}
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR9 1 ;;
{% else %}
    DEC LR15 1 ;;
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or n >= 96 else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR7 1 ; B channel ;;
last:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or n >= 96 else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR14 {{ chunks }} ;;
    DEC LR9 1 ;;
{% endif %}
    BLT.S CR0 LR9 batch ;;
    HALT ;;
