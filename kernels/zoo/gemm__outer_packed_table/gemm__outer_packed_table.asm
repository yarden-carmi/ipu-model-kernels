{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; SET LR6 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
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
    {# Use the K lanes for the dot product when N is too narrow for a vector MAC.
       Reduce directly into packed output lanes, in token-major order. #}
    SET LR15 CR1 ;;
tile:
    LD.MULT R0 LR0 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    SET LR5 CR0 ; SET LR11 LR2 ; SET LR12 CR0 ;;
{% for i in range(k // 255) %}
    INC LR12 255 ;;
{% endfor %}
{% if k % 255 %}    INC LR12 {{ k % 255 }} ;;{% endif %}
small_dot:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; INC LR11 {{ ((in0_d1 + 63) // 64) * ((64 * in0_d0 + 127) // 128) }} ; DEC LR12 1 ;;
    BLT.S CR0 LR12 small_dot ;;
{% else %}
    SET LR7 CR0 ; SET LR5 CR0 ; SET LR15 {{ cr.channel_config }}.L ;;
tile:
    SET LR11 LR2 ; SET LR1 LR14 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
wide_lane:
    BLT.S LR1 LR12 wide_lane_ready ;;
    DEC LR1 128 ; INC LR11 1 ; B wide_lane ;;
wide_lane_ready:
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    SET LR12 CR0 ;;
{% for i in range((k - 1) // 255) %}    INC LR12 255 ;;{% endfor %}
{% if (k - 1) % 255 %}    INC LR12 {{ (k - 1) % 255 }} ;;{% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR11 {{ ((in0_d1 + 63) // 64) * ((64 * in0_d0 + 127) // 128) }} ;;
{% if k > 1 %}
wide_dot:
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR5 1 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR11 {{ ((in0_d1 + 63) // 64) * ((64 * in0_d0 + 127) // 128) }} ; BLT.S CR0 LR12 wide_dot ;;
{% endif %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ;;
{% endif %}
{% if act_out0 == 'sigmoid' %}
    SET LR1 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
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
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ;;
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
    SET LR1 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.guard }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.guard }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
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
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ iq }} {{ cr.guard }} LR1 ;;
{% for i in range(31 if act_out0 == 'gelu' else 15) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ iq }} {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 32 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
{% for i in range(32 if act_out0 == 'gelu' else 16) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 {% endif %} ;;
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
    DEC LR15 1 ;;
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or (n >= 96 and act_out0 != 'quick_gelu') else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 {% if n > 64 %}; INC LR7 1{% endif %} ;;
    B tile ;;
last:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'sigmoid' or (n >= 96 and act_out0 != 'quick_gelu') else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; DEC LR9 1 ;;
{% if n <= 64 %}
    INC LR14 {{ in0_d0 }} ;;
    SET LR12 CR0 ;;
    INC LR12 {{ 64 * in0_d0 }} ;;
    BLT.S LR14 LR12 small_next ;;
    SET LR14 CR0 ; INC LR2 {{ (64 * in0_d0 + 127) // 128 }} ;;
small_next:
{% endif %}
{% if n > 64 %}
    INC LR6 1 ;;
    SET LR12 CR0 ;;
{% for i in range(in0_d1 // 255) %}    INC LR12 255 ;;{% endfor %}
{% if in0_d1 % 255 %}    INC LR12 {{ in0_d1 % 255 }} ;;{% endif %}
    BEQ LR6 LR12 wide_batch_next ;;
    INC LR14 {{ in0_d0 }} ;;
    SET LR12 CR0 ;;
{% for i in range((64 * in0_d0) // 255) %}    INC LR12 255 ;;{% endfor %}
{% if (64 * in0_d0) % 255 %}    INC LR12 {{ (64 * in0_d0) % 255 }} ;;{% endif %}
    BLT.S LR14 LR12 wide_next ;;
    SUB LR14 LR14 LR12 ; INC LR2 {{ (64 * in0_d0 + 127) // 128 }} ;;
    B wide_next ;;
wide_batch_next:
    SET LR6 CR0 ; SET LR2 CR0 ;;
{% set delta = ((in0_d1 - 1) % 64) * in0_d0 %}
{% for i in range(delta // 255) %}    DEC LR14 255 ;;{% endfor %}
{% if delta % 255 %}    DEC LR14 {{ delta % 255 }} ;;{% endif %}
    INC LR14 1 ;;
wide_next:
{% endif %}
    BLT.S CR0 LR9 batch ;;
    HALT ;;
