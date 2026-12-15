    SET LR0 CR0 ; SET LR6 LR1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    SET LR9 CR0 ;;
{% for i in range((in2_d0 * in2_d1 * in2_d3 + 254) // 255) %}
    INC LR9 {{ [255, in2_d0 * in2_d1 * in2_d3 - i * 255] | min }} ;;
{% endfor %}
copy2_head:
    SET LR8 CR0 ;;
{% for i in range((((in2_d2 + 127) // 128) + 254) // 255) %}
    INC LR8 {{ [255, (in2_d2 + 127) // 128 - i * 255] | min }} ;;
{% endfor %}
copy2_row:
    LD.MULT R0 LR6 CR0 ;;
    MULT.VE LR0 {{ cr.copy_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out2 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out2 }}.L {{ cr.out2 }} LR7 ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 copy2_row ;;
{% if (out2_d2 + 127) // 128 > (in2_d2 + 127) // 128 %}
    INC LR7 {{ (out2_d2 + 127) // 128 - (in2_d2 + 127) // 128 }} ;;
{% endif %}
    DEC LR9 1 ; BNE LR9 CR1 copy2_head ;;
    SET LR6 LR3 ; SET LR7 CR0 ; SET LR8 LR3 ;;
    DEC LR7 1 ;;
{% set count = in1_d0 * in1_d1 * in1_d3 * ((in1_d2 + 127) // 128 + 1) %}
{% for i in range((count + 254) // 255) %}
    INC LR8 {{ [255, count - i * 255] | min }} ;;
{% endfor %}
    DEC LR8 1 ;;
copy_in1:
    LD.MULT R0 LR6 CR0 ;;
    MULT.VE LR0 {{ cr.copy_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR7 ; INC LR6 1 ; INC LR7 1 ; BLT.S LR6 LR8 copy_in1 ;;
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    INC LR6 {{ (out1_d2 + 127) // 128 }} ;;
{% for i in range((out1_d0 * out1_d1 * out1_d3 + 254) // 255) %}
    INC LR9 {{ [255, out1_d0 * out1_d1 * out1_d3 - i * 255] | min }} ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
clear_key_pad:
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR6 ;;
    INC LR6 {{ (out1_d2 + 127) // 128 + 1 }} ; DEC LR9 1 ; BNE LR9 CR1 clear_key_pad ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR10 CR0 ; DEC LR6 1 ; SET LR15 CR0 ;;
{% for i in range((out0_d0 + 254) // 255) %}
    INC LR10 {{ [255, out0_d0 - i * 255] | min }} ;;
{% endfor %}
    INC LR15 {% if k % 128 == 0 %}127{% else %}128{% endif %} ;;
batch:
    SET LR9 CR0 ; SET LR11 CR0 ;;
{% for i in range((out0_d1 + 254) // 255) %}
    INC LR9 {{ [255, out0_d1 - i * 255] | min }} ;;
{% endfor %}
    SET LR12 CR0 ;;
{% for i in range((out0_d0 + 254) // 255) %}
    INC LR12 {{ [255, out0_d0 - i * 255] | min }} ;;
{% endfor %}
    SUB LR12 LR12 LR10 ;;
position:
    SET LR5 CR0 ; SET LR14 CR0 ;;
{% for i in range((((n + 127) // 128) + 254) // 255) %}
    INC LR14 {{ [255, ((n + 127) // 128) - i * 255] | min }} ;;
{% endfor %}
tile:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ;;
    SET LR4 CR0 ; SET LR7 CR0 ;;
{% for i in range((k - 1 + 254) // 255) %}
    INC LR7 {{ [255, k - 1 - i * 255] | min }} ;;
{% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% macro tap() %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% endmacro %}
dot:
{% if k % 128 == 0 %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR7 1 ; BLT.S LR4 LR15 dot ;;
    BEQ LR7 CR0 dot_done ;;
    SET LR4 CR0 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B dot ;;
{% else %}
    {{ tap() }}
    INC LR4 1 ; DEC LR7 1 ; BEQ LR7 CR1 dot_done ;;
    BLT.S LR4 LR15 dot ;;
    DEC LR4 128 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; B dot ;;
{% endif %}
dot_done:
    INC LR6 1 ; DEC LR14 1 ; BEQ LR14 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% for i in range((((in0_d2 + 127) // 128) + 254) // 255) %}
    INC LR1 {{ [255, ((in0_d2 + 127) // 128) - i * 255] | min }} ;;
{% endfor %}
    DEC LR9 1 ;;
    BNE LR9 CR0 position ;;
    DEC LR10 1 ; BNE LR10 CR1 batch ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    ADDBI LRD2 127 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
{% for i in range(((out0_d2 // 3 // 128) + 254) // 255) %}
    INC LR4 {{ [255, out0_d2 // 3 // 128 - i * 255] | min }} ;;
{% endfor %}
    INC LR6 {{ (in1_d2 - 1) // 128 }} ;;
{% for i in range(((out1_d1 // 2) + 254) // 255) %}
    INC LR8 {{ [255, out1_d1 // 2 - i * 255] | min }} ;;
{% endfor %}
{% macro append_key(half, suffix) %}
{% if (out0_d2 // 3) % 128 + half * 64 >= 128 %}
    INC LR4 1 ;;
{% endif %}
    LD.MULT R1 LR4 {{ cr.out0 }} ; SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR5 {{ 128 + ((out0_d2 // 3) % 128 + half * 64) % 128 }} ; INC LR7 {{ out1_d3 }} ;;
key_col_{{ suffix }}:
    LD.MULT R0 LR6 {{ cr.out1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out1 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR6 ;;
    INC LR6 {{ (out1_d2 + 127) // 128 + 1 }} ; INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR1 key_col_{{ suffix }} ;;
{% if (out0_d2 // 3) % 128 + half * 64 >= 128 %}
    DEC LR4 1 ;;
{% endif %}
{% endmacro %}
{% if out1_d1 >= 2 %}
key_pair:
    {{ append_key(0, 'a') }}
    {{ append_key(1, 'b') }}
    INC LR4 1 ; DEC LR8 1 ; BNE LR8 CR1 key_pair ;;
{% endif %}
{% if out1_d1 % 2 %}
    {{ append_key(0, 'tail') }}
{% endif %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ;;
{% for i in range(((2 * out0_d2 // 3 // 128) + 254) // 255) %}
    INC LR4 {{ [255, 2 * out0_d2 // 3 // 128 - i * 255] | min }} ;;
{% endfor %}
    INC LR6 {{ (in2_d2 // 128) }} ;;
{% for i in range(((out2_d1 // 2 + 254) // 255)) %}
    INC LR8 {{ [255, out2_d1 // 2 - i * 255] | min }} ;;
{% endfor %}
{% macro append_value(half, suffix) %}
    LD.MULT R1 LR4 {{ cr.out0 }} ; SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR5 128 ; INC LR7 {{ out2_d3 }} ;;
    INC LR5 {{ (2 * out0_d2 // 3) % 128 + half * 64 }} ;;
value_col_{{ suffix }}:
    LD.MULT R0 LR6 {{ cr.out2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out2 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ACTIVATE.QUANTIZE {{ act_out2 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out2 }}.L {{ cr.out2 }} LR6 ;;
    INC LR6 {{ (out2_d2 + 127) // 128 }} ; INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR1 value_col_{{ suffix }} ;;
{% endmacro %}
{% if out2_d1 >= 2 %}
value_pair:
    {{ append_value(0, 'a') }}
    {{ append_value(1, 'b') }}
    INC LR4 1 ; DEC LR8 1 ; BNE LR8 CR1 value_pair ;;
{% endif %}
{% if out2_d1 % 2 %}
    {{ append_value(0, 'tail') }}
{% endif %}
    HALT ;;
