// The report's SQL client for report-port.sh: signs in through the published SQL port with the InterSystems JDBC driver
// of the product image, as a report tool's driver does, and runs each statement it is given. Run with Java 11 or later
// in source mode, the driver on the class path:
//
//   java -cp intersystems-jdbc.jar Client.java HOST PORT NAMESPACE 'label=statement' ...
//
// The user and password come from REPORT_USER and REPORT_PASSWORD, never from an argument. Prints one line per
// statement: "allowed LABEL ROWS" (rows read, or rows changed) or "refused LABEL CODE", where CODE is the driver's
// error code (the SQLCODE). A sign-in that fails prints "signin refused CODE" and the client exits 3.
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;

public class Client {
    public static void main(String[] args) throws Exception {
        String url = "jdbc:IRIS://" + args[0] + ":" + args[1] + "/" + args[2];
        Connection connection;
        try {
            DriverManager.setLoginTimeout(20);
            connection = DriverManager.getConnection(url, System.getenv("REPORT_USER"), System.getenv("REPORT_PASSWORD"));
        } catch (SQLException e) {
            System.out.println("signin refused " + e.getErrorCode());
            System.exit(3);
            return;
        }
        System.out.println("signin allowed");
        for (int i = 3; i < args.length; i++) {
            String label = args[i].substring(0, args[i].indexOf('='));
            String sql = args[i].substring(args[i].indexOf('=') + 1);
            try (Statement statement = connection.createStatement()) {
                statement.setQueryTimeout(60);
                long rows = 0;
                if (statement.execute(sql)) {
                    try (ResultSet rs = statement.getResultSet()) {
                        while (rs.next()) rows++;
                    }
                } else {
                    rows = statement.getUpdateCount();
                }
                System.out.println("allowed " + label + " " + rows);
            } catch (SQLException e) {
                System.out.println("refused " + label + " " + e.getErrorCode());
            }
        }
        connection.close();
    }
}
