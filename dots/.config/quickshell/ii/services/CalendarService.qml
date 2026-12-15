// https://github.com/AvengeMedia/DankMaterialShell/blob/master/Services/CalendarService.qml

import QtQuick
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import Qt.labs.platform
import qs.modules.common.functions
import qs.modules.common
import "ics.js" as Ics

Singleton {
    id: root

    property bool khalAvailable: false
    property var khalEvents: []
    property var icsEventsByUrl: ({})
    property var icsEvents: []
    property var events: khalEvents.concat(icsEvents)
    property var weekdays: [
          Translation.tr("Sunday"), 
          Translation.tr("Monday"), 
          Translation.tr("Tuesday"), 
          Translation.tr("Wednesday"), 
          Translation.tr("Thursday"), 
          Translation.tr("Friday"), 
          Translation.tr("Saturday"),

        ];
    property var sortedWeekdays: root.weekdays.map((_, i) => weekdays[(i+Config.options.time.firstDayOfWeek+1)%7]);
    property var eventsInWeek: [
            {
              name:  sortedWeekdays[0],
              events: [
                {
                  title: "Example: You need to install khal to view events",
                  start: "7:30",
                  end: "9:20",
                  color: Appearance.m3colors.m3error   
                },
              ]
            },
            {
              name: sortedWeekdays[1],
              events: []
            },
            {
              name: sortedWeekdays[2],
              events: []
            },
            {
              name: sortedWeekdays[3],
              events: []
            },
            {
              name: sortedWeekdays[4],
              events: []
            },
            {
              name: sortedWeekdays[5],
              events: []
            },
            {
              name: sortedWeekdays[6],
              events: []
            }
          ]
 

    // Process for checking khal configuration
    Process {
        id: khalCheckProcess

        // Through bash so a machine without khal reports a non-zero exit
        // instead of failing to start the process and warning about it.
        command: ["bash", "-c", "command -v khal >/dev/null && khal list today"]
        running: true
        onExited: (exitCode) => {
          root.khalAvailable = (exitCode === 0);
          if(root.khalAvailable){
            interval.running = true
          }       
        }
      }


      function getTasksByDate(currentDate) {
        const res = [];
        
        const currentDay = currentDate.getDate();
        const currentMonth = currentDate.getMonth();
        const currentYear = currentDate.getFullYear();

        for (let i = 0; i < root.events.length; i++) {
            const taskDate = new Date(root.events[i]['startDate']);
            if (
                taskDate.getDate() === currentDay &&
                taskDate.getMonth() === currentMonth &&
                taskDate.getFullYear() === currentYear
              ) {
                res.push(root.events[i]);
              }
        }

        return res;
      }


      function getEventsInWeek() {
        const d = new Date();
        const num_day_today = d.getDay();
        let result = [];
        for (let i = 0; i < root.weekdays.length; i++) {
            const dayOffset = (i + Config.options.time.firstDayOfWeek+1); 
            d.setDate(d.getDate() - d.getDay() + dayOffset %7);
            const events = this.getTasksByDate(d);
            const name_weekday = root.weekdays[d.getDay()];
            let obj = {
                "name": name_weekday,
                "events": []
              };
              events.forEach((evt, i) => {
                let start_time = Qt.formatDateTime(evt["startDate"], "hh:mm");
                let end_time = Qt.formatDateTime(evt["endDate"], "hh:mm");
                let title = evt["content"];
                obj["events"].push({
                    "start": start_time,
                    "end": end_time,
                    "title": title,
                    "color": evt['color'],
                    "description": evt['description']
                });
              });
              result.push(obj)

          }
        
        return result;
      }

    // Process for loading events
    Process {
      id: getEventsProcess
      running: false
        // get events for 3 months
        command: ["khal", "list", "--json", "title", "--json", "start-date", "--json" ,"start-time", "--json" ,"end-time", "--json", "description",    Qt.formatDate((() => { let d = new Date(); d.setMonth(d.getMonth() - 3); return d; })(), "dd/MM/yyyy") ,Qt.formatDate((() => { let d = new Date(); d.setMonth(d.getMonth() + 3); return d; })(), "dd/MM/yyyy")]
        stdout: StdioCollector {

          onStreamFinished:{
            let events = []
            let lines = this.text.split('\n')
             for(let line of lines){
               line = line.trim()
               if (!line || line === "[]")
                    continue
                let dayEvents
                try { dayEvents = JSON.parse(line) } catch (e) { continue } // one bad day, not the whole calendar
                for(let event of dayEvents){
                  let startDateParts = event['start-date'].split('/')
                  let startTimeParts = event['start-time'] 
                      ? event['start-time'].split(':').map(Number) 
                      : [0, 0];

                  let endTimeParts = event['end-time'] 
                      ? event['end-time'].split(':').map(Number) 
                      : [23, 59]; // event is the whole day if start and end time are not set
             
                  
                  let startDate = new Date(parseInt(startDateParts[2]),
                                           parseInt(startDateParts[1]) - 1,
                                           parseInt(startDateParts[0]),
                                           parseInt(startTimeParts[0]), 
                                           parseInt(startTimeParts[1]))
                  
                  let endDate = new Date(parseInt(startDateParts[2]),
                                           parseInt(startDateParts[1]) - 1,
                                           parseInt(startDateParts[0]),
                                           parseInt(endTimeParts[0]), 
                                           parseInt(endTimeParts[1]))

                  events.push({
                      "content": event['title'],
                      "startDate": startDate,
                      "endDate": endDate,
                      "color": ColorUtils.stringToColor(event['title']), 
                      "allDay": !event['start-time'],
                      "description": event['description'] ?? ""
                  })
                }
              }
              root.khalEvents = events
              root.eventsInWeek = root.getEventsInWeek()
          }
    
        }
      }

      Timer {
        id: interval
        running: false
        interval: Config.options?.resources?.updateInterval ?? 3000
        repeat: true
        triggeredOnStart: true
        onTriggered: getEventsProcess.running = true
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready && (Config.options?.calendar?.icsUrls ?? []).length > 0) {
                root.fetchIcsFeeds();
            }
        }
    }

    Component.onCompleted: {
        if (Config.ready && (Config.options?.calendar?.icsUrls ?? []).length > 0) {
            root.fetchIcsFeeds();
        }
    }

    // Google Calendar via "secret address in iCal format" feeds
    Timer {
        id: icsInterval
        running: (Config.options?.calendar?.icsUrls ?? []).length > 0
        interval: 15 * 60 * 1000 // Google only regenerates these feeds every few hours
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchIcsFeeds()
    }

    function fetchIcsFeeds() {
        const urls = Config.options?.calendar?.icsUrls ?? [];
        if (urls.length === 0) return;
        const winStart = new Date();
        winStart.setMonth(winStart.getMonth() - 3);
        const winEnd = new Date();
        winEnd.setMonth(winEnd.getMonth() + 3);
        urls.forEach(url => {
            if (!url) return;
            const xhr = new XMLHttpRequest();
            xhr.onreadystatechange = () => {
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    return;
                if (xhr.status !== 200 && xhr.status !== 0)
                    return;
                try {
                    root.icsEventsByUrl[url] = Ics.parseEvents(xhr.responseText, winStart, winEnd).map(ev => ({
                        "content": ev.title,
                        "startDate": ev.start,
                        "endDate": ev.end,
                        "allDay": !!ev.allDay,
                        "color": ColorUtils.stringToColor(ev.title),
                        "description": ev.description || ""
                    }));
                    root.icsEvents = Object.values(root.icsEventsByUrl)
                        .reduce((acc, list) => acc.concat(list), []);
                    root.events = root.khalEvents.concat(root.icsEvents);
                    root.eventsInWeek = root.getEventsInWeek();
                } catch (e) {
                    console.warn("[CalendarService] Failed to parse ICS from:", url, e);
                }
            };
            xhr.open("GET", url);
            xhr.send();
        });
    }



      
      Process {
        id: khalAddTaskProcess
        running: false
      }



      function addItem(item){
        let title =  item['content']
        let formattedDate = Qt.formatDate(item['date'], "dd/MM/yyyy")
        khalAddTaskProcess.command = ["khal", "new", formattedDate, title]
        khalAddTaskProcess.running = true
      }


    Process {
        id: khalRemoveProcess
        running: false
      }

    // khal cannot delete without a TTY (pimutils/khal#603), so the row goes from its db.
    // Match the whole iCal SUMMARY line as a quoted literal: a LIKE pattern also hit
    // "Meeting" when deleting "Meet", and a quote in the title broke out of the SQL.
    function removeItem(item) {
        const summary = "SUMMARY:" + String(item.content ?? "").replace(/\\/g, "\\\\")
            .replace(/;/g, "\\;").replace(/,/g, "\\,").replace(/\n/g, "\\n");
        const line = "char(10) || '" + summary.replace(/'/g, "''") + "'";
        khalRemoveProcess.command = ["sqlite3",
            String(StandardPaths.standardLocations(StandardPaths.HomeLocation)[0]).replace("file://", "") + "/.local/share/khal/khal.db",
            `DELETE FROM events WHERE instr(item, ${line} || char(13, 10)) > 0 OR instr(item, ${line} || char(10)) > 0;`];
        khalRemoveProcess.running = true;
    }
}
