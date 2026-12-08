{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.structures ~ '.L' %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set narrow = in0_d2 < 128 %}
{% set cached = in0_d2 < 256 and in0_d2 != 128 %}
{% set blocks = (cout + 127) // 128 %}
{% set parts = 3 %}
{% macro offset(reg, n) %}
{% for a in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, n|abs-a]|min }} ;;
{% endfor %}
{% endmacro %}
{# Consume the current weight vector while fetching the next one. #}
{% macro mac(scalar, n=parts, branch='', first=false) %}
{% for part in range(n) %}
 MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if first and loop.first else 'ACC.ADD' }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {{ branch if loop.last else '' }} ;;
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if not cached %}
 SET LR15 CR0 ;; INC LR15 128 ;;
{% endif %}
row:
 SET LR3 CR0 ; SET LR4 CR0 ;;
{% if cached %}
 {% if narrow %}
 LD.MULT R1 LR0 {{ cr.weights }} ;;
 {% endif %}
 {# Select the vertical taps once per output row. Narrow rows can use an
     explicit zero in R1; two-chunk rows use an out-of-range sentinel. #}
 {% for y in range(kh) %}
 SET LR{{9+y}} LR2 ;;
 {{ offset('LR' ~ (9+y), y-padding) }}
 BLT.S LR{{9+y}} CR0 pad_{{y}} ;;
 BLT.S LR{{9+y}} {{ cr.height }} {{ 'col' if loop.last else 'ready_' ~ y }} ;;
 pad_{{y}}:
 SET LR{{9+y}} CR0 ;;
 INC LR{{9+y}} {{ 128 if narrow else 255 }} ;;
 {% if not loop.last %}ready_{{y}}:{% endif %}
 {% endfor %}
{% endif %}
col:
 SET LR5 CR1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% for b in range(blocks) %}
 {{ mac('CR1', 3, first=true) }}
 {% for x in range(kw) %}
 {% set label = b ~ '_' ~ x %}
 SET LR6 LR4 ; SET LR7 LR3 ;;
 {{ offset('LR6', (x-padding)*chunks) }}
 {{ offset('LR7', x-padding) }}
 BLT.S LR7 CR0 skip_{{ label }} ;;
  BGE.S LR7 {{ cr.width }}.L skip_{{ label }} ;;
  {% if cached %}
 ADD LR8 LR6 {{ cr.last_channel }} ;;
  {% if narrow %}SUB LR6 LR6 {{ cr.input_tiles }} ;;{% endif %}
 channel_{{ label }}:
  {% if narrow %}
  LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.input_tiles }} ;;
  {% else %}
  LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR7 LR6 CR1 ;;
  LD.MULT R1 LR7 {{ cr.in0 }} ;;
  {% endif %}
   {% for y in range(kh) %}
    {% set yl = label ~ '_' ~ y %}
    {% if not narrow %}
    BGE.S LR{{9+y}} {{ cr.height }} blank_{{yl}} ;;
    {% endif %}
    {{ mac('LR' ~ (9+y), parts, '; BLT.S LR6 LR8 channel_' ~ label if loop.last and narrow else '') }}
    {% if not narrow %}
    valid_{{yl}}:
    {% endif %}
   {% endfor %}
   {% if not narrow %}
   ADD LR6 LR6 {{ cr.input_tiles }} ; BLT.S LR6 LR8 channel_{{label}} ;;
   {% endif %}
 {% else %}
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
 ADD LR8 LR10 {{ cr.last_channel }} ;;
 SUB LR10 LR10 {{ cr.input_tiles }} ;;
 channel_{{ label }}:
 LD.MULT R0 LR10 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.input_tiles }} ;;
 {{ mac('LR9', parts, '; BLT.S LR10 LR8 channel_' ~ label) }}
 B next_y_{{label}} ;;
 skip_y_{{label}}:
 {{ offset('LR5', parts * cin) }}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
 next_y_{{label}}:
 INC LR11 1 ; BLT.S LR11 LR12 tap_{{label}} ;;
 {% endif %}
 B next_{{ label }} ;;
  skip_{{ label }}:
  ADD LR5 LR5 {{ cr.skip_x }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
  {% if cached and not narrow %}
  B next_{{ label }} ;;
  {% for y in range(kh) %}
  blank_{{ label }}_{{ y }}:
  INC LR5 {{ parts }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; B valid_{{ label }}_{{ y }} ;;
  {% endfor %}
  {% endif %}
 next_{{ label }}:
 NOP ;;
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.pixels }} LR3 ; SET LR7 {{ cr.x_config }}.L ;;
 LD.MULT R0 LR3 {{ cr.pixels }} ; INC LR7 1 ;;
 ADD LR7 LR7 LR3 ; MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.x_config }}.H {{ cr.pixels }} LR7 ;;
{% endfor %}
 INC LR3 {{ stride }} ; INC LR4 {{ stride*chunks }} ; BLT.S LR3 {{ cr.x_config }}.L col ;;
 {# Transpose the completed scanline, one channel at a time. #}
 SET LR4 LR1 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 {{ offset('LR7', cout-1) }}
 {{ offset('LR8', out0_d2) }}
 SUB LR4 LR4 LR8 ;;
 SET LR10 CR0 ; SET LR11 CR0 ; SET LR6 {{ cr.x_config }}.L ;;
 INC LR11 128 ; INC LR6 1 ;;
 transpose_channel:
 SET LR3 CR0 ; SET LR12 CR0 ; SET LR5 LR6 ;;
 LD.MULT R0 LR3 {{ cr.pixels }} ;;
 LD.MULT R1 LR5 {{ cr.pixels }} ;;
 DEC LR12 1 ;;
 {% macro gather(load=false) %}
 MULT.EE LR10 CR1 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM.FIRST LR12 {{ cr.width }}.H ; INC LR12 1 {% if load %}; INC LR3 {{ stride }} ; LD.MULT R0 LR3 {{ cr.pixels }} {% endif %} ;;
 MULT.EE LR11 CR1 0 LR0 {{ ds }} {{ cr.x_config }}.H ; AGG.SUM LR12 {{ cr.width }}.H {% if load %}; INC LR5 {{ stride }} ; LD.MULT R1 LR5 {{ cr.pixels }} ; BLT.S LR3 {{ cr.x_config }}.L transpose_x {% endif %} ;;
 {% endmacro %}
 {% if out0_d3 > 1 %}
 transpose_x:
 {{ gather(true) }}
 {% endif %}
 {{ gather() }}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.structures }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR4 LR4 LR8 ; INC LR10 1 ; INC LR11 1 ; BLT.S LR10 LR7 transpose_channel ;;
 INC LR1 1 ; INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.end_y }} row ;;
 HALT ;;
