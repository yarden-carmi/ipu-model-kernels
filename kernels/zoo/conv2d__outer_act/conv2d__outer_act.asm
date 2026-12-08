{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set narrow = in0_d2 < 128 %}
{% set blocks = (cout + 127) // 128 %}
{% set mixed = stride == 2 and kh == 3 and narrow %}
{% set parts = 2 %}
{% macro offset(reg, n) %}
{% for a in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, n|abs-a]|min }} ;;
{% endfor %}
{% endmacro %}
{# Consume the current weight vector while fetching the next one. #}
{% macro mac(scalar, n=parts, branch='') %}
{% for part in range(n) %}
 MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if n == 3 and loop.first else 'ACC.ADD' }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {{ branch if loop.last else '' }} ;;
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if narrow %}
 LD.MULT R1 LR0 {{ cr.weights }} ;;
{% else %}
 SET LR15 CR0 ;; INC LR15 128 ;;
{% endif %}
row:
 SET LR3 CR0 ; SET LR4 CR0 ;;
{% if narrow %}
 {# Select the vertical taps once per output row. Index 128 reads the
    explicit zero row in R1, rather than relying on input padding. #}
 {% for y in range(kh) %}
 SET LR{{9+y}} LR2 ;;
 {{ offset('LR' ~ (9+y), y-padding) }}
 BLT.S LR{{9+y}} CR0 pad_{{y}} ;;
 BLT.S LR{{9+y}} {{ cr.height }} {{ 'col' if loop.last else 'ready_' ~ y }} ;;
 pad_{{y}}:
 SET LR{{9+y}} CR0 ;;
 INC LR{{9+y}} 128 ;;
 {% if not loop.last %}ready_{{y}}:{% endif %}
 {% endfor %}
{% endif %}
col:
 SET LR5 CR1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% for b in range(blocks) %}
 {{ mac('CR1', 3) }}
 {% for x in range(kw) %}
 {% set label = b ~ '_' ~ x %}
 SET LR6 LR4 ; SET LR7 LR3 ;;
 {{ offset('LR6', (x-padding)*chunks) }}
 {{ offset('LR7', x-padding) }}
 BLT.S LR7 CR0 skip_{{ label }} ;;
 BGE.S LR7 {{ cr.width }} skip_{{ label }} ;;
 ADD LR8 LR6 {{ cr.last_channel }} ;;
 {% if narrow %}
 SUB LR6 LR6 {{ cr.input_tiles }} ;;
 channel_{{ label }}:
 LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.input_tiles }} ;;
 {% for y in range(kh) %}{{ mac('LR' ~ (9+y), 1 if mixed and y != 1 else parts, '; BLT.S LR6 LR8 channel_' ~ label if loop.last else '') }}{% endfor %}
 {% else %}
 channel_{{ label }}:
 SET LR11 LR2 ; SET LR12 LR2 ;;
 {{ offset('LR11', -padding) }}
 {{ offset('LR12', kh-padding-1) }}
 tap_{{ label }}:
 SET LR9 LR11 ; SET LR10 LR6 ;;
 BLT.S LR9 CR0 skip_y_{{label}} ;;
 BGE.S LR9 {{ cr.height }} skip_y_{{label}} ;;
 {% for c in range(1,chunks) %}
 BLT.S LR9 LR15 loaded_y_{{label}} ;;
 DEC LR9 128 ; INC LR10 1 ;;
 {% endfor %}
 loaded_y_{{label}}:
 LD.MULT R0 LR10 {{ cr.in0 }} ;;
 {{ mac('LR9') }}
 B next_y_{{label}} ;;
 skip_y_{{label}}:
 INC LR5 {{ parts }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
 next_y_{{label}}:
 INC LR11 1 ; BLT.S LR11 LR12 tap_{{label}} ;;
 ADD LR6 LR6 {{ cr.input_tiles }} ; BLT.S LR6 LR8 channel_{{ label }} ;;
 {% endif %}
 B next_{{ label }} ;;
 skip_{{ label }}:
 ADD LR5 LR5 {{ cr.skip_x }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
 next_{{ label }}:
 NOP ;;
 {% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if loop.last else ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
{% endfor %}
 INC LR3 {{ stride }} ; INC LR4 {{ stride*chunks }} ; BLT.S LR3 {{ cr.end_x }} col ;;
 INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.end_y }} row ;;
 HALT ;;
